// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {PumpFactoryV1} from "../../src/PumpFactoryV1.sol";
import {BondingCurveV1} from "../../src/BondingCurveV1.sol";
import {ProtocolController} from "../../src/ProtocolController.sol";
import {MockMigrator} from "../mocks/MockMigrator.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";

/// @notice Token and ETH accounting of migrate() after the C-01 fix: the token side is scaled by
///         TO_DEX_LIQUIDITY_BPS just like the ETH side, and the remainder is burned.
contract MigrationAccountingTest is Test {
    PumpFactoryV1 internal factory;
    ProtocolController internal controller;
    MockMigrator internal migrator;

    address internal admin = makeAddr("admin");
    address internal feeRecipient = makeAddr("feeRecipient");
    address internal creator = makeAddr("creator");
    address internal trader = makeAddr("trader");

    uint256 internal constant EXPECTED_DEX_TOKENS =
        (EconomicsConstants.LIQUIDITY_ALLOCATION * EconomicsConstants.TO_DEX_LIQUIDITY_BPS)
            / EconomicsConstants.BASIS_POINTS;

    function setUp() public {
        controller = new ProtocolController(admin, admin, feeRecipient);
        migrator = new MockMigrator();
        factory = new PumpFactoryV1(address(controller), address(migrator));
        migrator.setFactory(address(factory));
        vm.deal(creator, 100 ether);
        vm.deal(trader, 100 ether);
    }

    function _graduatedCurve() internal returns (address token, address curve) {
        vm.prank(creator);
        (token, curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Acct", "ACC", "ipfs://acct", bytes32("acct"), 0, block.timestamp + 1 hours
        );

        uint256 maxEth = BondingCurveV1(payable(curve)).maxBuyInput();
        vm.prank(trader);
        BondingCurveV1(payable(curve)).buy{value: maxEth}(0, block.timestamp + 1 hours);
    }

    function test_migrate_scalesTokenSideByToDexLiquidityBps() public {
        (address token, address curve) = _graduatedCurve();

        BondingCurveV1.CurveState memory before = BondingCurveV1(payable(curve)).getState();
        uint256 expectedBurn =
            before.saleTokensRemaining + (EconomicsConstants.LIQUIDITY_ALLOCATION - EXPECTED_DEX_TOKENS);

        BondingCurveV1(payable(curve)).migrate();

        // The mock migrator never spends the allowance, so it still reflects what was offered.
        assertEq(IERC20(token).allowance(curve, address(migrator)), EXPECTED_DEX_TOKENS);
        assertEq(IERC20(token).totalSupply(), EconomicsConstants.TOTAL_SUPPLY - expectedBurn);
    }

    function test_migrate_forwardsMatchingEthShare() public {
        (, address curve) = _graduatedCurve();

        BondingCurveV1.CurveState memory before = BondingCurveV1(payable(curve)).getState();
        uint256 expectedListingFee =
            (before.realEthReserve * (EconomicsConstants.BASIS_POINTS - EconomicsConstants.TO_DEX_LIQUIDITY_BPS))
                / EconomicsConstants.BASIS_POINTS;
        uint256 expectedDexEth = before.realEthReserve - expectedListingFee;
        uint256 feeBefore = feeRecipient.balance;

        BondingCurveV1(payable(curve)).migrate();

        assertEq(address(migrator).balance, expectedDexEth);
        assertEq(feeRecipient.balance, feeBefore + expectedListingFee);
        assertEq(address(curve).balance, 0);

        BondingCurveV1.CurveState memory st = BondingCurveV1(payable(curve)).getState();
        assertEq(st.realEthReserve, 0);
        assertEq(st.liquidityTokenReserve, 0);
        assertEq(uint256(st.status), uint256(BondingCurveV1.CurveStatus.Migrated));
    }

    /// @dev The deposited ratio must equal the price the pool is initialised at.
    function test_migrate_depositedRatioMatchesTerminalPrice() public {
        (, address curve) = _graduatedCurve();

        BondingCurveV1.CurveState memory before = BondingCurveV1(payable(curve)).getState();
        uint256 dexEth =
            (before.realEthReserve * EconomicsConstants.TO_DEX_LIQUIDITY_BPS) / EconomicsConstants.BASIS_POINTS;

        uint160 sqrtP = BondingCurveV1(payable(curve)).terminalSqrtPriceX96();
        uint256 poolTokensPerEth = (uint256(sqrtP) * uint256(sqrtP)) >> 192;

        assertEq(EXPECTED_DEX_TOKENS / dexEth, poolTokensPerEth);
    }

    function test_migrate_setsPoolAddressOnlyAfterMigration() public {
        (, address curve) = _graduatedCurve();
        assertEq(BondingCurveV1(payable(curve)).pool(), address(0));

        (address migratedPool,) = BondingCurveV1(payable(curve)).migrate();

        assertTrue(migratedPool != address(0));
        assertEq(BondingCurveV1(payable(curve)).pool(), migratedPool);
    }
}
