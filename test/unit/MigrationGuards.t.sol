// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {UniswapV3Migrator} from "../../src/UniswapV3Migrator.sol";
import {PermanentLiquidityLocker} from "../../src/PermanentLiquidityLocker.sol";
import {ProtocolController} from "../../src/ProtocolController.sol";
import {ProtocolErrors} from "../../src/errors/ProtocolErrors.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";

contract MockUniswapV3Pool {
    uint160 public sqrtPriceX96;
    uint128 public liq;

    function set(uint160 sqrtPriceX96_, uint128 liquidity_) external {
        sqrtPriceX96 = sqrtPriceX96_;
        liq = liquidity_;
    }

    function liquidity() external view returns (uint128) {
        return liq;
    }

    function slot0() external view returns (uint160, int24, uint16, uint16, uint16, uint32, bool) {
        return (sqrtPriceX96, 0, 0, 0, 0, 0x0d480d48, true); // realistic PancakeSwap V3 feeProtocol (> uint8)
    }
}

contract UniswapV3MigratorHarness is UniswapV3Migrator {
    constructor(
        address positionManager_,
        address v3Factory_,
        address weth_,
        address locker_,
        address controller_,
        address factory_,
        uint24 poolFee_
    ) UniswapV3Migrator(positionManager_, v3Factory_, weth_, locker_, controller_, factory_, poolFee_) {}

    function assertPoolReady(address pool, uint160 expectedSqrtPriceX96) external view {
        _assertPoolReadyForMigration(pool, expectedSqrtPriceX96);
    }
}

contract MigrationGuardsTest is Test {
    UniswapV3MigratorHarness internal migrator;
    MockUniswapV3Pool internal pool;

    uint160 internal constant EXPECTED = 1_000_000_000_000_000_000_000;

    function setUp() public {
        address admin = makeAddr("admin");
        ProtocolController controller = new ProtocolController(admin, admin, admin);
        PermanentLiquidityLocker locker = new PermanentLiquidityLocker(admin, makeAddr("npm"));
        migrator = new UniswapV3MigratorHarness(
            makeAddr("npm"),
            makeAddr("v3Factory"),
            makeAddr("weth"),
            address(locker),
            address(controller),
            address(0),
            EconomicsConstants.UNISWAP_V3_FEE
        );
        pool = new MockUniswapV3Pool();
    }

    function test_assertPoolReady_okAtExactPrice() public {
        pool.set(EXPECTED, 0);
        migrator.assertPoolReady(address(pool), EXPECTED);
    }

    function test_assertPoolReady_okWithinTolerance() public {
        uint160 within = uint160(
            (uint256(EXPECTED)
                    * (EconomicsConstants.BASIS_POINTS - EconomicsConstants.MIGRATION_SQRT_PRICE_TOLERANCE_BPS))
                / EconomicsConstants.BASIS_POINTS
        );
        pool.set(within, 0);
        migrator.assertPoolReady(address(pool), EXPECTED);
    }

    /// @dev Pre-existing liquidity is fine as long as the price is right; rejecting it let anyone
    ///      block migration permanently by seeding dust liquidity.
    function test_assertPoolReady_okWithLiquidityAtCorrectPrice() public {
        pool.set(EXPECTED, 1);
        migrator.assertPoolReady(address(pool), EXPECTED);
    }

    function test_assertPoolReady_revertWhenPriceTooLow() public {
        uint160 tooLow = uint160(
            (uint256(EXPECTED)
                    * (EconomicsConstants.BASIS_POINTS - EconomicsConstants.MIGRATION_SQRT_PRICE_TOLERANCE_BPS - 1))
                / EconomicsConstants.BASIS_POINTS
        );
        pool.set(tooLow, 0);
        vm.expectRevert(ProtocolErrors.PoolPriceMismatch.selector);
        migrator.assertPoolReady(address(pool), EXPECTED);
    }

    function test_assertPoolReady_revertWhenPriceTooHigh() public {
        uint160 tooHigh = uint160(
            (uint256(EXPECTED)
                    * (EconomicsConstants.BASIS_POINTS + EconomicsConstants.MIGRATION_SQRT_PRICE_TOLERANCE_BPS + 1))
                / EconomicsConstants.BASIS_POINTS
        );
        pool.set(tooHigh, 0);
        vm.expectRevert(ProtocolErrors.PoolPriceMismatch.selector);
        migrator.assertPoolReady(address(pool), EXPECTED);
    }
}
