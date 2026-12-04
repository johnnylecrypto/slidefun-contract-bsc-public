// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console2} from "forge-std/Test.sol";
import {UniswapV3Migrator} from "../../src/UniswapV3Migrator.sol";
import {PermanentLiquidityLocker} from "../../src/PermanentLiquidityLocker.sol";
import {ProtocolController} from "../../src/ProtocolController.sol";
import {ProtocolErrors} from "../../src/errors/ProtocolErrors.sol";
import {INonfungiblePositionManager} from "../../src/interfaces/IUniswapV3.sol";

/// @notice PoC for H-02 residual: _forcePriceToExpected() gives up when the squatted pool holds
///         in-range liquidity, so a griefer who seeds liquidity at a WRONG price permanently blocks
///         migrate(). The fork suite covers mispricing with an empty pool and seeding at the
///         correct price, but not this combination.
///
/// These mocks stand in for Uniswap only to make the migrator's control flow observable. The claim
/// under test is a branch reachability claim about UniswapV3Migrator, not about Uniswap itself.
contract MockPool {
    uint160 public price;
    uint128 public liq;

    constructor(uint160 price_, uint128 liq_) {
        price = price_;
        liq = liq_;
    }

    function slot0() external view returns (uint160, int24, uint16, uint16, uint16, uint32, bool) {
        return (price, 0, 0, 0, 0, 0x0d480d48, true); // realistic PancakeSwap V3 feeProtocol (> uint8)
    }

    function liquidity() external view returns (uint128) {
        return liq;
    }

    /// @dev Would move the price for a real empty pool. Records that it was reached.
    function swap(address, bool, int256, uint160 limit, bytes calldata) external returns (int256, int256) {
        price = limit;
        return (0, 0);
    }
}

contract MockPositionManager {
    address public immutable poolAddr;

    constructor(address poolAddr_) {
        poolAddr = poolAddr_;
    }

    function createAndInitializePoolIfNecessary(address, address, uint24, uint160) external payable returns (address) {
        return poolAddr;
    }

    function mint(INonfungiblePositionManager.MintParams calldata)
        external
        payable
        returns (uint256, uint128, uint256, uint256)
    {
        return (1, 0, 0, 0);
    }

    function safeTransferFrom(address, address, uint256) external {}
}

contract MockV3Factory {
    address public immutable poolAddr;

    constructor(address poolAddr_) {
        poolAddr = poolAddr_;
    }

    function getPool(address, address, uint24) external view returns (address) {
        return poolAddr;
    }
}

contract MockWeth {
    function deposit() external payable {}

    function balanceOf(address) external pure returns (uint256) {
        return 0;
    }

    function transfer(address, uint256) external pure returns (bool) {
        return true;
    }

    function transferFrom(address, address, uint256) external pure returns (bool) {
        return true;
    }

    function approve(address, uint256) external pure returns (bool) {
        return true;
    }
}

/// @dev Reports every address as a valid curve, so the isCurve() gate is not what we are testing.
contract MockPumpFactory {
    function isCurve(address) external pure returns (bool) {
        return true;
    }
}

contract GriefSeededLiquidityPoC is Test {
    uint160 internal constant EXPECTED = 1 << 96; // price 1.0
    address internal memeToken;

    function setUp() public {
        // Placed at a high address so WETH sorts as token0 deterministically, with real code so
        // that SafeERC20 calls against it succeed.
        memeToken = address(0xDeaDbeefdEAdbeefdEadbEEFdeadbeEFdEaDbeeF);
        vm.etch(memeToken, address(new MockWeth()).code);
    }

    function _deployMigrator(uint160 poolPrice, uint128 poolLiq)
        internal
        returns (UniswapV3Migrator migrator, MockPool pool)
    {
        pool = new MockPool(poolPrice, poolLiq);
        MockPositionManager pm = new MockPositionManager(address(pool));
        MockV3Factory v3f = new MockV3Factory(address(pool));
        MockWeth weth = new MockWeth();
        PermanentLiquidityLocker locker = new PermanentLiquidityLocker(address(this), address(pm));
        MockPumpFactory pumpFactory = new MockPumpFactory();

        ProtocolController controller = new ProtocolController(address(this), address(this), address(this));
        migrator = new UniswapV3Migrator(
            address(pm), address(v3f), address(weth), address(locker), address(controller), address(pumpFactory), 10_000
        );
    }

    /// @dev Griefer seeds in-range liquidity at a wrong price: migrate() can never succeed.
    function test_H02residual_seededLiquidityAtWrongPriceBlocksMigration() public {
        // Price 50% below expected, with in-range liquidity present.
        (UniswapV3Migrator migrator, MockPool pool) = _deployMigrator(EXPECTED / 2, 1000);

        console2.log("pool price before   ", pool.price());
        console2.log("expected price      ", EXPECTED);
        console2.log("pool liquidity      ", pool.liq());

        vm.deal(address(this), 10 ether);
        vm.expectRevert(ProtocolErrors.PoolPriceMismatch.selector);
        migrator.migrateLiquidity{value: 1 ether}(address(this), memeToken, 1 ether, 1e24, EXPECTED);

        // The price sweep bailed out, leaving the pool mispriced.
        assertEq(pool.price(), EXPECTED / 2, "price sweep must have been skipped");
        console2.log("pool price after    ", pool.price());
    }

    /// @dev Control: identical mispricing but an EMPTY pool reaches the sweep instead of reverting,
    ///      so `liquidity() != 0` is what makes the difference. The end-to-end empty-pool case is
    ///      covered on a fork by test_fork_migrationSurvivesPreCreatedMispricedPool.
    function test_H02residual_control_emptyPoolReachesTheSweep() public {
        (UniswapV3Migrator migrator, MockPool pool) = _deployMigrator(EXPECTED / 2, 0);

        vm.deal(address(this), 10 ether);
        // Mint is mocked out, so this proceeds past the price check rather than reverting on it.
        try migrator.migrateLiquidity{value: 1 ether}(address(this), memeToken, 1 ether, 1e24, EXPECTED) {} catch {}

        assertEq(pool.price(), EXPECTED, "empty pool must be swept to the expected price");
        console2.log("swept price         ", pool.price());
    }

    // --- plumbing so the migrator can treat this contract as the curve / token ---

    function transfer(address, uint256) external pure returns (bool) {
        return true;
    }

    function transferFrom(address, address, uint256) external pure returns (bool) {
        return true;
    }

    function approve(address, uint256) external pure returns (bool) {
        return true;
    }

    function allowance(address, address) external pure returns (uint256) {
        return type(uint256).max;
    }

    function balanceOf(address) external pure returns (uint256) {
        return 0;
    }

    function onERC721Received(address, address, uint256, bytes calldata) external pure returns (bytes4) {
        return this.onERC721Received.selector;
    }

    receive() external payable {}
}
