// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {BondingCurveMath} from "./libraries/BondingCurveMath.sol";
import {EconomicsConstants} from "./libraries/EconomicsConstants.sol";
import {EconomicsMath} from "./libraries/EconomicsMath.sol";
import {ProtocolErrors} from "./errors/ProtocolErrors.sol";
import {IMemeTokenV1, IProtocolController, IUniswapV3Migrator} from "./interfaces/Interfaces.sol";

/// @title BondingCurveV1
/// @notice Per-token virtual constant-product bonding curve with graduation and migration.
contract BondingCurveV1 is ReentrancyGuard {
    using SafeERC20 for IERC20;

    enum CurveStatus {
        Trading,
        GraduationPending,
        Migrated,
        Rescued
    }

    struct CurveState {
        uint256 virtualEthReserve;
        uint256 virtualTokenReserve;
        uint256 ethOffset;
        uint256 tokenOffset;
        uint256 realEthReserve;
        uint256 saleTokensRemaining;
        uint256 liquidityTokenReserve;
        CurveStatus status;
    }

    event TradeExecuted(
        address indexed token,
        address indexed trader,
        bool indexed isBuy,
        uint256 amountIn,
        uint256 amountOut,
        uint256 protocolFee,
        uint256 creatorFee,
        uint256 realEthReserve,
        uint256 virtualEthReserve,
        uint256 virtualTokenReserve
    );

    event CurveEnded(
        address indexed token,
        address indexed curve,
        uint256 ethReserve,
        uint256 tokenLiquidityReserve,
        uint160 terminalSqrtPriceX96
    );

    event StuckEthRescued(address indexed token, address indexed recipient, uint256 amount);

    event LiquidityMigrated(
        address indexed token,
        address indexed pool,
        uint256 indexed positionId,
        uint256 ethAmount,
        uint256 tokenAmount,
        address locker
    );

    address public factory;
    address public token;
    address public creator;
    address public controller;
    address public migrator;

    address public pool;
    uint160 public terminalSqrtPriceX96;

    /// @notice When the curve entered GraduationPending; the rescue window is measured from here.
    uint64 public graduationTimestamp;

    /// @dev Long enough that a healthy migration always happens first, so rescue can never be used
    ///      to front-run one. Migration is permissionless and takes one transaction.
    uint256 public constant RESCUE_DELAY = 30 days;

    bytes32 private constant DEFAULT_ADMIN_ROLE = bytes32(0);

    uint256 public tradeFeeBps;
    uint256 public graduationEthThreshold;
    uint256 public toDexLiquidityBps;

    CurveState public state;
    bool private _initialized;

    modifier whenTrading() {
        if (state.status != CurveStatus.Trading) revert ProtocolErrors.CurveNotTrading();
        _;
    }

    modifier whenNotPaused() {
        if (IProtocolController(controller).isPaused()) revert ProtocolErrors.ProtocolPaused();
        _;
    }

    constructor() {}

    function initialize(
        address factory_,
        address token_,
        address creator_,
        address controller_,
        address migrator_,
        address pool_,
        uint160 terminalSqrtPriceX96_,
        uint256 tradeFeeBps_,
        uint256 graduationEthThreshold_,
        uint256 toDexLiquidityBps_
    ) external {
        if (_initialized) revert ProtocolErrors.InvalidStatus();
        if (msg.sender != factory_) revert ProtocolErrors.UnauthorizedCaller();
        if (
            factory_ == address(0) || token_ == address(0) || creator_ == address(0) || controller_ == address(0)
                || migrator_ == address(0)
        ) {
            revert ProtocolErrors.InvalidAddress();
        }

        _initialized = true;
        factory = factory_;
        token = token_;
        creator = creator_;
        controller = controller_;
        migrator = migrator_;
        pool = pool_;
        terminalSqrtPriceX96 = terminalSqrtPriceX96_;
        tradeFeeBps = tradeFeeBps_;
        graduationEthThreshold = graduationEthThreshold_;
        toDexLiquidityBps = toDexLiquidityBps_;

        uint256 ethOffset_ = EconomicsMath.ethOffset(graduationEthThreshold_);

        state = CurveState({
            virtualEthReserve: EconomicsMath.virtualEthReserveInit(graduationEthThreshold_),
            virtualTokenReserve: EconomicsMath.virtualTokenReserveInit(),
            ethOffset: ethOffset_,
            tokenOffset: EconomicsConstants.TOKEN_OFFSET,
            realEthReserve: 0,
            saleTokensRemaining: EconomicsConstants.BONDING_CURVE_AMOUNT,
            liquidityTokenReserve: EconomicsConstants.LIQUIDITY_ALLOCATION,
            status: CurveStatus.Trading
        });
    }

    function buy(uint256 minTokensOut, uint256 deadline)
        external
        payable
        nonReentrant
        whenNotPaused
        whenTrading
        returns (uint256 tokensOut)
    {
        if (block.timestamp > deadline) revert ProtocolErrors.DeadlineExpired();
        if (msg.value == 0) revert ProtocolErrors.ZeroAmount();

        BondingCurveMath.Reserves memory reserves = _reserves();
        uint256 actualEthIn;
        uint256 fee;
        (tokensOut, actualEthIn, fee) = BondingCurveMath.quoteBuyExactIn(reserves, tradeFeeBps, msg.value);

        if (tokensOut < minTokensOut) revert ProtocolErrors.SlippageExceeded();

        uint256 netEth = actualEthIn - fee;

        state.virtualEthReserve += netEth;
        state.virtualTokenReserve -= tokensOut;
        state.realEthReserve += netEth;
        state.saleTokensRemaining -= tokensOut;

        _accrueFee(fee);

        IERC20(token).safeTransfer(msg.sender, tokensOut);

        emit TradeExecuted(
            token,
            msg.sender,
            true,
            actualEthIn,
            tokensOut,
            fee,
            0,
            state.realEthReserve,
            state.virtualEthReserve,
            state.virtualTokenReserve
        );

        _checkGraduation();

        if (actualEthIn < msg.value) {
            _refundEth(msg.sender, msg.value - actualEthIn);
        }
    }

    function sell(uint256 tokenAmount, uint256 minEthOut, uint256 deadline)
        external
        nonReentrant
        whenNotPaused
        whenTrading
        returns (uint256 ethOut)
    {
        if (block.timestamp > deadline) revert ProtocolErrors.DeadlineExpired();
        if (tokenAmount == 0) revert ProtocolErrors.ZeroAmount();

        BondingCurveMath.Reserves memory reserves = _reserves();
        uint256 actualTokenIn;
        uint256 fee;
        (ethOut, actualTokenIn, fee) = BondingCurveMath.quoteSellExactIn(reserves, tradeFeeBps, tokenAmount);

        if (ethOut < minEthOut) revert ProtocolErrors.SlippageExceeded();

        uint256 paymentFromReserve = ethOut + fee;
        if (state.realEthReserve < paymentFromReserve) revert ProtocolErrors.InsufficientReserve();

        state.virtualTokenReserve += actualTokenIn;
        state.virtualEthReserve -= paymentFromReserve;
        state.realEthReserve -= paymentFromReserve;
        state.saleTokensRemaining += actualTokenIn;

        IERC20(token).safeTransferFrom(msg.sender, address(this), actualTokenIn);

        _sendEth(msg.sender, ethOut);
        _accrueFee(fee);

        emit TradeExecuted(
            token,
            msg.sender,
            false,
            actualTokenIn,
            ethOut,
            fee,
            0,
            state.realEthReserve,
            state.virtualEthReserve,
            state.virtualTokenReserve
        );
    }

    function migrate() external nonReentrant returns (address migratedPool, uint256 positionId) {
        if (state.status != CurveStatus.GraduationPending) revert ProtocolErrors.CurveNotReadyForMigration();

        uint256 listingFee = (state.realEthReserve * (EconomicsConstants.BASIS_POINTS - toDexLiquidityBps))
            / EconomicsConstants.BASIS_POINTS;
        uint256 dexEth = state.realEthReserve - listingFee;

        // The token side must be scaled by the same factor as the ETH side, otherwise the deposited
        // ratio no longer matches the price the pool is initialised at and mint() fails its own
        // slippage check.
        uint256 dexTokens = (state.liquidityTokenReserve * toDexLiquidityBps) / EconomicsConstants.BASIS_POINTS;

        if (listingFee > 0) {
            state.realEthReserve -= listingFee;
            _sendEth(IProtocolController(controller).protocolFeeRecipient(), listingFee);
        }

        uint256 toBurn = state.saleTokensRemaining + (state.liquidityTokenReserve - dexTokens);
        state.realEthReserve -= dexEth;
        state.liquidityTokenReserve = 0;
        state.status = CurveStatus.Migrated;

        IERC20(token).forceApprove(migrator, dexTokens);

        address locker;
        (migratedPool, positionId, locker) = _migrateLiquidity(dexEth, dexTokens);
        pool = migratedPool;

        if (toBurn > 0) {
            IMemeTokenV1(token).burn(toBurn);
        }

        emit LiquidityMigrated(token, migratedPool, positionId, dexEth, dexTokens, locker);
    }

    function _migrateLiquidity(uint256 dexEth, uint256 dexTokens)
        internal
        returns (address migratedPool, uint256 positionId, address locker)
    {
        (migratedPool, positionId) = IUniswapV3Migrator(migrator).migrateLiquidity{value: dexEth}(
            address(this), token, dexEth, dexTokens, terminalSqrtPriceX96
        );
        locker = IUniswapV3Migrator(migrator).locker();
    }

    function quoteBuyExactIn(uint256 ethAmount) external view returns (uint256 tokensOut, uint256 fee) {
        BondingCurveMath.Reserves memory reserves = _reserves();
        (tokensOut,, fee) = BondingCurveMath.quoteBuyExactIn(reserves, tradeFeeBps, ethAmount);
    }

    function quoteSellExactIn(uint256 tokenAmount) external view returns (uint256 ethOut, uint256 fee) {
        BondingCurveMath.Reserves memory reserves = _reserves();
        (ethOut,, fee) = BondingCurveMath.quoteSellExactIn(reserves, tradeFeeBps, tokenAmount);
    }

    function maxBuyInput() external view returns (uint256) {
        return BondingCurveMath.maxBuyEthIn(_reserves(), tradeFeeBps);
    }

    function getState() external view returns (CurveState memory) {
        return state;
    }

    function initialBuyFor(address recipient, uint256 minTokensOut, uint256 deadline)
        external
        payable
        nonReentrant
        whenTrading
        returns (uint256 tokensOut)
    {
        if (msg.sender != factory) revert ProtocolErrors.UnauthorizedCaller();
        if (msg.value == 0) return 0;
        if (block.timestamp > deadline) revert ProtocolErrors.DeadlineExpired();

        BondingCurveMath.Reserves memory reserves = _reserves();
        uint256 actualEthIn;
        uint256 fee;
        (tokensOut, actualEthIn, fee) = BondingCurveMath.quoteBuyExactIn(reserves, tradeFeeBps, msg.value);

        if (tokensOut < minTokensOut) revert ProtocolErrors.SlippageExceeded();

        uint256 netEth = actualEthIn - fee;
        state.virtualEthReserve += netEth;
        state.virtualTokenReserve -= tokensOut;
        state.realEthReserve += netEth;
        state.saleTokensRemaining -= tokensOut;

        _accrueFee(fee);
        IERC20(token).safeTransfer(recipient, tokensOut);

        emit TradeExecuted(
            token,
            recipient,
            true,
            actualEthIn,
            tokensOut,
            fee,
            0,
            state.realEthReserve,
            state.virtualEthReserve,
            state.virtualTokenReserve
        );

        _checkGraduation();

        // msg.sender is the factory, which cannot receive ETH; the residue belongs to `recipient`.
        if (actualEthIn < msg.value) {
            _refundEth(recipient, msg.value - actualEthIn);
        }
    }

    /// @notice Last-resort exit for a curve whose migration cannot complete, so that a permanent
    ///         failure in the migration path degrades to a delayed off-chain refund instead of a
    ///         permanent loss. Only the protocol admin may call it, and only long after graduation.
    /// @dev Sets status to Rescued, which permanently closes migrate(): once the ETH has left, the
    ///      deposit ratio no longer matches the pool price and a later migration would be unsound.
    function rescueStuckEth(address recipient) external nonReentrant returns (uint256 amount) {
        if (state.status != CurveStatus.GraduationPending) revert ProtocolErrors.InvalidStatus();

        uint256 unlocksAt = uint256(graduationTimestamp) + RESCUE_DELAY;
        if (block.timestamp < unlocksAt) revert ProtocolErrors.RescueNotUnlocked(unlocksAt);
        if (!IProtocolController(controller).hasRole(DEFAULT_ADMIN_ROLE, msg.sender)) {
            revert ProtocolErrors.UnauthorizedCaller();
        }
        if (recipient == address(0)) revert ProtocolErrors.InvalidAddress();

        amount = state.realEthReserve;
        if (amount == 0) revert ProtocolErrors.ZeroAmount();

        state.realEthReserve = 0;
        state.status = CurveStatus.Rescued;

        _sendEth(recipient, amount);

        emit StuckEthRescued(token, recipient, amount);
    }

    function _checkGraduation() internal {
        if (
            state.status == CurveStatus.Trading
                && (state.saleTokensRemaining == 0 || state.realEthReserve >= graduationEthThreshold)
        ) {
            state.status = CurveStatus.GraduationPending;
            graduationTimestamp = uint64(block.timestamp);
            emit CurveEnded(
                token, address(this), state.realEthReserve, state.liquidityTokenReserve, terminalSqrtPriceX96
            );
        }
    }

    function _reserves() internal view returns (BondingCurveMath.Reserves memory reserves) {
        reserves = BondingCurveMath.Reserves({
            virtualEthReserve: state.virtualEthReserve,
            virtualTokenReserve: state.virtualTokenReserve,
            ethOffset: state.ethOffset,
            tokenOffset: state.tokenOffset
        });
    }

    function _accrueFee(uint256 fee) internal {
        if (fee == 0) return;
        _sendEth(IProtocolController(controller).protocolFeeRecipient(), fee);
    }

    function _sendEth(address to, uint256 amount) internal {
        (bool success,) = to.call{value: amount}("");
        if (!success) revert ProtocolErrors.TransferFailed();
    }

    function _refundEth(address to, uint256 amount) internal {
        if (amount > 0) _sendEth(to, amount);
    }
}
