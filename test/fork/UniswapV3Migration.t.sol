// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";

import {PumpFactoryV1} from "../../src/PumpFactoryV1.sol";
import {BondingCurveV1} from "../../src/BondingCurveV1.sol";
import {ProtocolController} from "../../src/ProtocolController.sol";
import {UniswapV3Migrator} from "../../src/UniswapV3Migrator.sol";
import {PermanentLiquidityLocker} from "../../src/PermanentLiquidityLocker.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";
import {IUniswapV3Pool, INonfungiblePositionManager} from "../../src/interfaces/IUniswapV3.sol";
import {IWETH} from "../../src/interfaces/IWETH.sol";

/// @notice Fork E2E against PancakeSwap V3 on BSC. Uses `BSC_RPC_URL` or the foundry `bsc` RPC alias
///         (set `BSC_RPC_URL=bsc_testnet` to run against chain 97), and pins to `FORK_BLOCK` when set.
contract UniswapV3MigrationForkTest is Test {
    // PancakeSwap V3 factory is the same on BSC mainnet (56) and testnet (97); the position manager is NOT
    // (0x46A1…4364 on testnet is an unrelated contract whose mint() reverts).
    address internal constant V3_FACTORY = 0x0BFbCF9fa4f9C56B0F40a671Ad40E0805A091865;
    address internal constant NPM_MAINNET = 0x46A15B0b27311cedF172AB29E4f4766fbE7F4364;
    address internal constant NPM_TESTNET = 0x427bF5b37357632377eCbEC9de3626C71A5396c1;
    address internal constant WBNB_MAINNET = 0xbb4CdB9CBd36B01bD1cBaEBF2De08d9173bc095c;
    address internal constant WBNB_TESTNET = 0xae13d989daC2f0dEbFf460aC112a837C89BAa7cd;

    address internal WETH;
    address internal POSITION_MANAGER;

    int24 internal constant TICK_SPACING = 200;
    int24 internal constant MIN_TICK = -887_272;
    int24 internal constant MAX_TICK = 887_272;
    uint160 internal constant MIN_SQRT_RATIO = 4_295_128_739;

    address internal admin = makeAddr("admin");
    address internal creator = makeAddr("creator");
    address internal griefer = makeAddr("griefer");

    PermanentLiquidityLocker internal locker;
    UniswapV3Migrator internal migrator;
    PumpFactoryV1 internal factory;

    function _selectBscFork() internal {
        string memory rpc = vm.envOr("BSC_RPC_URL", string("bsc"));
        uint256 forkBlock = vm.envOr("FORK_BLOCK", uint256(0));
        if (forkBlock == 0) {
            vm.createSelectFork(rpc);
        } else {
            vm.createSelectFork(rpc, forkBlock);
        }
        if (block.chainid == 56) {
            (WETH, POSITION_MANAGER) = (WBNB_MAINNET, NPM_MAINNET);
        } else if (block.chainid == 97) {
            (WETH, POSITION_MANAGER) = (WBNB_TESTNET, NPM_TESTNET);
        } else {
            revert("unsupported fork chain");
        }
    }

    function _deployProtocol() internal {
        ProtocolController controller = new ProtocolController(admin, admin, admin);
        locker = new PermanentLiquidityLocker(admin, POSITION_MANAGER);
        migrator = new UniswapV3Migrator(
            POSITION_MANAGER,
            V3_FACTORY,
            WETH,
            address(locker),
            address(controller),
            address(0),
            EconomicsConstants.UNISWAP_V3_FEE
        );
        factory = new PumpFactoryV1(address(controller), address(migrator));

        // Migrator.setFactory is deployer-gated; this test contract is the deployer.
        migrator.setFactory(address(factory));
    }

    /// @dev Creates a token and buys the whole sale allocation so the curve is GraduationPending.
    function _graduatedCurve(bytes32 salt) internal returns (address token, address curve) {
        vm.deal(creator, 10 ether);
        vm.prank(creator);
        (token, curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Fork", "FRK", "ipfs://fork", salt, 0, block.timestamp + 1 hours
        );

        assertEq(BondingCurveV1(payable(curve)).pool(), address(0), "pool deferred to migrate");

        uint256 maxEth = BondingCurveV1(payable(curve)).maxBuyInput();
        vm.prank(creator);
        BondingCurveV1(payable(curve)).buy{value: maxEth}(0, block.timestamp + 1 hours);

        BondingCurveV1.CurveState memory state = BondingCurveV1(payable(curve)).getState();
        assertEq(uint256(state.status), uint256(BondingCurveV1.CurveStatus.GraduationPending));
    }

    /// @dev Same as above, but the griefer buys first so it ends up holding meme tokens.
    function _graduatedCurveWithGrieferHoldings(bytes32 salt) internal returns (address token, address curve) {
        vm.deal(creator, 10 ether);
        vm.prank(creator);
        (token, curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Grief", "GRF", "ipfs://grief", salt, 0, block.timestamp + 1 hours
        );

        vm.deal(griefer, 10 ether);
        vm.prank(griefer);
        BondingCurveV1(payable(curve)).buy{value: 0.5 ether}(0, block.timestamp + 1 hours);

        uint256 maxEth = BondingCurveV1(payable(curve)).maxBuyInput();
        vm.prank(creator);
        BondingCurveV1(payable(curve)).buy{value: maxEth}(0, block.timestamp + 1 hours);

        BondingCurveV1.CurveState memory state = BondingCurveV1(payable(curve)).getState();
        assertEq(uint256(state.status), uint256(BondingCurveV1.CurveStatus.GraduationPending));
    }

    function _expectedOrientedPrice(address token, address curve) internal view returns (uint160) {
        uint160 sqrtP = BondingCurveV1(payable(curve)).terminalSqrtPriceX96();
        return WETH < token ? sqrtP : uint160((uint256(2 ** 192)) / uint256(sqrtP));
    }

    function _sorted(address token) internal view returns (address token0, address token1) {
        return WETH < token ? (WETH, token) : (token, WETH);
    }

    function test_fork_mainnet_positionManagerExists() public {
        _selectBscFork();

        assertGt(POSITION_MANAGER.code.length, 0, "position manager must exist on fork");
    }

    function test_fork_fullMigrationFlow() public {
        _selectBscFork();
        _deployProtocol();
        (address token, address curve) = _graduatedCurve(bytes32("fork-salt"));

        (address migratedPool, uint256 positionId) = BondingCurveV1(payable(curve)).migrate();

        assertTrue(migratedPool != address(0));
        assertEq(BondingCurveV1(payable(curve)).pool(), migratedPool);
        assertGt(positionId, 0);
        assertEq(IERC721(POSITION_MANAGER).ownerOf(positionId), address(locker));
        assertGt(IUniswapV3Pool(migratedPool).liquidity(), 0);
        assertEq(
            uint256(BondingCurveV1(payable(curve)).getState().status), uint256(BondingCurveV1.CurveStatus.Migrated)
        );

        // Dust reclaim: migrator must not retain WETH or meme tokens after mint.
        assertEq(IERC20(WETH).balanceOf(address(migrator)), 0);
        assertEq(IERC20(token).balanceOf(address(migrator)), 0);
    }

    /// @notice H-02: the pool address is derived from the token pair, so anyone can create and
    ///         initialise it at a wrong price before migration. Migration must still go through.
    function test_fork_migrationSurvivesPreCreatedMispricedPool() public {
        _selectBscFork();
        _deployProtocol();
        (address token, address curve) = _graduatedCurve(bytes32("grief-salt"));

        (address token0, address token1) = _sorted(token);
        uint160 expected = _expectedOrientedPrice(token, curve);

        vm.prank(griefer);
        address squatted = INonfungiblePositionManager(POSITION_MANAGER)
            .createAndInitializePoolIfNecessary(token0, token1, EconomicsConstants.UNISWAP_V3_FEE, expected / 2);
        (uint160 griefedPrice,,,,,,) = IUniswapV3Pool(squatted).slot0();
        assertTrue(griefedPrice != expected, "pool must start mispriced");

        (address migratedPool, uint256 positionId) = BondingCurveV1(payable(curve)).migrate();

        assertEq(migratedPool, squatted, "must reuse the pre-created pool");
        assertGt(positionId, 0);
        assertEq(IERC721(POSITION_MANAGER).ownerOf(positionId), address(locker));
        assertGt(IUniswapV3Pool(migratedPool).liquidity(), 0);
    }

    /// @notice Worst case for the price sweep: the pool is initialised at the very bottom of the
    ///         valid range, so migrate() has to walk the whole tick space back to the terminal price.
    function test_fork_migrationSurvivesExtremeMispricing() public {
        _selectBscFork();
        _deployProtocol();
        (address token, address curve) = _graduatedCurve(bytes32("extreme-salt"));

        (address token0, address token1) = _sorted(token);

        vm.prank(griefer);
        INonfungiblePositionManager(POSITION_MANAGER)
            .createAndInitializePoolIfNecessary(token0, token1, EconomicsConstants.UNISWAP_V3_FEE, MIN_SQRT_RATIO + 1);

        uint256 gasBefore = gasleft();
        (, uint256 positionId) = BondingCurveV1(payable(curve)).migrate();
        emit log_named_uint("migrate() gas with full-range sweep", gasBefore - gasleft());

        assertGt(positionId, 0);
        assertEq(IERC721(POSITION_MANAGER).ownerOf(positionId), address(locker));
    }

    /// @notice A griefer that seeds the pool with in-range liquidity at the *correct* price must not
    ///         be able to block migration: the deposited ratio still matches, so mint() succeeds.
    function test_fork_migrationSurvivesPreSeededLiquidityAtCorrectPrice() public {
        _selectBscFork();
        _deployProtocol();
        (address token, address curve) = _graduatedCurveWithGrieferHoldings(bytes32("seed-salt"));

        (address token0, address token1) = _sorted(token);
        uint160 expected = _expectedOrientedPrice(token, curve);

        vm.startPrank(griefer);
        INonfungiblePositionManager(POSITION_MANAGER)
            .createAndInitializePoolIfNecessary(token0, token1, EconomicsConstants.UNISWAP_V3_FEE, expected);

        IWETH(WETH).deposit{value: 0.01 ether}();
        IWETH(WETH).approve(POSITION_MANAGER, type(uint256).max);
        IERC20(token).approve(POSITION_MANAGER, type(uint256).max);

        uint256 wethAmount = 0.01 ether;
        uint256 tokenAmount = IERC20(token).balanceOf(griefer);
        INonfungiblePositionManager(POSITION_MANAGER)
            .mint(
                INonfungiblePositionManager.MintParams({
                token0: token0,
                token1: token1,
                fee: EconomicsConstants.UNISWAP_V3_FEE,
                tickLower: (MIN_TICK / TICK_SPACING) * TICK_SPACING,
                tickUpper: (MAX_TICK / TICK_SPACING) * TICK_SPACING,
                amount0Desired: token0 == WETH ? wethAmount : tokenAmount,
                amount1Desired: token0 == WETH ? tokenAmount : wethAmount,
                amount0Min: 0,
                amount1Min: 0,
                recipient: griefer,
                deadline: block.timestamp + 1 hours
            })
            );
        vm.stopPrank();

        address seeded = migrator.pools(token) == address(0)
            ? INonfungiblePositionManager(POSITION_MANAGER)
                .createAndInitializePoolIfNecessary(token0, token1, EconomicsConstants.UNISWAP_V3_FEE, expected)
            : migrator.pools(token);
        assertGt(IUniswapV3Pool(seeded).liquidity(), 0, "griefer liquidity must be in range");

        (, uint256 positionId) = BondingCurveV1(payable(curve)).migrate();
        assertGt(positionId, 0);
        assertEq(IERC721(POSITION_MANAGER).ownerOf(positionId), address(locker));
    }
}
