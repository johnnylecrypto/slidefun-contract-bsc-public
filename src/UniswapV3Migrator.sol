// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";

import {IUniswapV3Factory, IUniswapV3Pool, INonfungiblePositionManager} from "./interfaces/IUniswapV3.sol";

import {ProtocolErrors} from "./errors/ProtocolErrors.sol";
import {EconomicsConstants} from "./libraries/EconomicsConstants.sol";
import {IMemeTokenV1, IPumpFactoryV1, IProtocolController} from "./interfaces/Interfaces.sol";
import {IWETH} from "./interfaces/IWETH.sol";
import {PermanentLiquidityLocker} from "./PermanentLiquidityLocker.sol";

/// @title UniswapV3Migrator
/// @notice Initializes WBNB/meme pools and migrates graduated curve liquidity into locked PancakeSwap V3 positions.
/// @dev Contract name and `weth` naming kept from the Uniswap V3 version for ABI / backend compatibility.
///      On BSC `weth` is WBNB and "ETH" amounts are native BNB.
contract UniswapV3Migrator {
    using SafeERC20 for IERC20;

    /// @dev 1% fee tier on PancakeSwap V3 uses tick spacing 200 (same as Uniswap V3).
    int24 internal constant TICK_SPACING = 200;
    int24 internal constant MIN_TICK = -887_272;
    int24 internal constant MAX_TICK = 887_272;

    INonfungiblePositionManager public immutable positionManager;
    IUniswapV3Factory public immutable v3Factory;
    IWETH public immutable weth;
    PermanentLiquidityLocker public immutable locker;
    address public immutable controller;
    address public immutable deployer;
    uint24 public immutable poolFee;

    address public factory;
    mapping(address => address) public pools;

    event MigrationDustReclaimed(address indexed token, uint256 ethAmount, uint256 tokenAmount);

    constructor(
        address positionManager_,
        address v3Factory_,
        address weth_,
        address locker_,
        address controller_,
        address factory_,
        uint24 poolFee_
    ) {
        if (
            positionManager_ == address(0) || v3Factory_ == address(0) || weth_ == address(0) || locker_ == address(0)
                || controller_ == address(0)
        ) {
            revert ProtocolErrors.InvalidAddress();
        }
        positionManager = INonfungiblePositionManager(positionManager_);
        v3Factory = IUniswapV3Factory(v3Factory_);
        weth = IWETH(weth_);
        locker = PermanentLiquidityLocker(locker_);
        controller = controller_;
        deployer = msg.sender;
        poolFee = poolFee_;
        if (factory_ != address(0)) {
            factory = factory_;
        }
    }

    function setFactory(address factory_) external {
        if (msg.sender != deployer) revert ProtocolErrors.UnauthorizedCaller();
        if (factory != address(0)) revert ProtocolErrors.InvalidStatus();
        if (factory_ == address(0)) revert ProtocolErrors.InvalidAddress();
        factory = factory_;
    }

    function migrateLiquidity(
        address curve,
        address token,
        uint256 ethAmount,
        uint256 tokenAmount,
        uint160 sqrtPriceX96_
    ) external payable returns (address pool, uint256 positionId) {
        if (!IPumpFactoryV1(factory).isCurve(curve)) revert ProtocolErrors.UnauthorizedCurve();
        if (msg.sender != curve) revert ProtocolErrors.UnauthorizedCaller();
        if (msg.value != ethAmount) revert ProtocolErrors.InvalidPoolConfiguration();

        (address token0, address token1) = _sortTokens(address(weth), token);
        uint160 expectedSqrtPriceX96 = _orientSqrtPrice(token0, sqrtPriceX96_);

        positionManager.createAndInitializePoolIfNecessary(token0, token1, poolFee, expectedSqrtPriceX96);
        pool = v3Factory.getPool(token0, token1, poolFee);
        if (pool == address(0)) revert ProtocolErrors.InvalidPoolConfiguration();
        pools[token] = pool;

        _forcePriceToExpected(pool, expectedSqrtPriceX96);
        _assertPoolReadyForMigration(pool, expectedSqrtPriceX96);

        IERC20(token).safeTransferFrom(msg.sender, address(this), tokenAmount);

        weth.deposit{value: ethAmount}();

        uint256 amount0Desired = token0 == address(weth) ? ethAmount : tokenAmount;
        uint256 amount1Desired = token0 == address(weth) ? tokenAmount : ethAmount;

        uint256 amount0Min =
            (amount0Desired * (EconomicsConstants.BASIS_POINTS - EconomicsConstants.MIGRATION_MINT_SLIPPAGE_BPS))
                / EconomicsConstants.BASIS_POINTS;
        uint256 amount1Min =
            (amount1Desired * (EconomicsConstants.BASIS_POINTS - EconomicsConstants.MIGRATION_MINT_SLIPPAGE_BPS))
                / EconomicsConstants.BASIS_POINTS;

        IERC20(token0).forceApprove(address(positionManager), amount0Desired);
        IERC20(token1).forceApprove(address(positionManager), amount1Desired);

        int24 tickLower = (MIN_TICK / TICK_SPACING) * TICK_SPACING;
        int24 tickUpper = (MAX_TICK / TICK_SPACING) * TICK_SPACING;

        (positionId,,,) = positionManager.mint(
            INonfungiblePositionManager.MintParams({
                token0: token0,
                token1: token1,
                fee: poolFee,
                tickLower: tickLower,
                tickUpper: tickUpper,
                amount0Desired: amount0Desired,
                amount1Desired: amount1Desired,
                amount0Min: amount0Min,
                amount1Min: amount1Min,
                recipient: address(this),
                deadline: block.timestamp + 1 hours
            })
        );

        IERC721(address(positionManager)).safeTransferFrom(address(this), address(locker), positionId);

        _reclaimDust(token);
    }

    /// @dev Only the price matters. mint() derives the amounts it takes from the current price and the
    ///      tick range alone, so pre-existing liquidity does not change what this deposit costs.
    ///      Rejecting a non-empty pool instead handed anyone a permanent denial of service: seeding
    ///      dust liquidity at the correct price was enough to block migration forever.
    function _assertPoolReadyForMigration(address pool, uint160 expectedSqrtPriceX96) internal view {
        (uint160 currentSqrtPriceX96,,,,,,) = IUniswapV3Pool(pool).slot0();
        if (!_withinPriceTolerance(currentSqrtPriceX96, expectedSqrtPriceX96)) {
            revert ProtocolErrors.PoolPriceMismatch();
        }
    }

    function _withinPriceTolerance(uint160 currentSqrtPriceX96, uint160 expectedSqrtPriceX96)
        internal
        pure
        returns (bool)
    {
        uint256 lower =
            (uint256(expectedSqrtPriceX96)
                    * (EconomicsConstants.BASIS_POINTS - EconomicsConstants.MIGRATION_SQRT_PRICE_TOLERANCE_BPS))
                / EconomicsConstants.BASIS_POINTS;
        uint256 upper =
            (uint256(expectedSqrtPriceX96)
                    * (EconomicsConstants.BASIS_POINTS + EconomicsConstants.MIGRATION_SQRT_PRICE_TOLERANCE_BPS))
                / EconomicsConstants.BASIS_POINTS;
        return uint256(currentSqrtPriceX96) >= lower && uint256(currentSqrtPriceX96) <= upper;
    }

    /// @dev The pool address is derived from the token pair, so anyone can create and initialise it
    ///      ahead of migration at an arbitrary price. While it holds no liquidity the price can be
    ///      pushed back to the expected value without spending anything.
    function _forcePriceToExpected(address pool, uint160 expectedSqrtPriceX96) internal {
        (uint160 currentSqrtPriceX96,,,,,,) = IUniswapV3Pool(pool).slot0();
        if (_withinPriceTolerance(currentSqrtPriceX96, expectedSqrtPriceX96)) return;
        if (IUniswapV3Pool(pool).liquidity() != 0) return;

        IUniswapV3Pool(pool)
            .swap(address(this), currentSqrtPriceX96 > expectedSqrtPriceX96, 1, expectedSqrtPriceX96, "");
    }

    /// @dev Only reachable through _forcePriceToExpected, which sweeps a pool with no liquidity and
    ///      therefore owes nothing. A non-zero debt means real liquidity was crossed; refuse to pay.
    ///      PancakeSwap V3 pools call `pancakeV3SwapCallback` (not `uniswapV3SwapCallback`).
    function pancakeV3SwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata) external pure {
        if (amount0Delta > 0 || amount1Delta > 0) revert ProtocolErrors.UnexpectedAmount();
    }

    function _reclaimDust(address token) internal {
        uint256 ethDust = IERC20(address(weth)).balanceOf(address(this));
        uint256 tokenDust = IERC20(token).balanceOf(address(this));

        if (ethDust > 0) {
            weth.withdraw(ethDust);
            address feeRecipient = IProtocolController(controller).protocolFeeRecipient();
            (bool success,) = feeRecipient.call{value: ethDust}("");
            if (!success) revert ProtocolErrors.TransferFailed();
        }

        if (tokenDust > 0) {
            IMemeTokenV1(token).burn(tokenDust);
        }

        if (ethDust > 0 || tokenDust > 0) {
            emit MigrationDustReclaimed(token, ethDust, tokenDust);
        }
    }

    function _sortTokens(address tokenA, address tokenB) internal pure returns (address token0, address token1) {
        if (tokenA > tokenB) (tokenA, tokenB) = (tokenB, tokenA);
        return (tokenA, tokenB);
    }

    /// @dev `sqrtPriceX96` is sqrt(meme/WETH) * 2^96 at the terminal curve price.
    function _orientSqrtPrice(address token0, uint160 sqrtPriceX96) internal view returns (uint160) {
        if (token0 == address(weth)) {
            return sqrtPriceX96;
        }
        return uint160((uint256(2 ** 192)) / uint256(sqrtPriceX96));
    }

    receive() external payable {}
}
