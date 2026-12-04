// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {PumpFactoryV1} from "../../src/PumpFactoryV1.sol";
import {BondingCurveV1} from "../../src/BondingCurveV1.sol";
import {ProtocolController} from "../../src/ProtocolController.sol";
import {MockMigrator} from "../mocks/MockMigrator.sol";
import {ProtocolErrors} from "../../src/errors/ProtocolErrors.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";

/// @notice M-01: rescueStuckEth is the backstop for a curve whose migration cannot complete. It must
///         be unreachable on the happy path and reachable only by the protocol admin, long after
///         graduation.
contract StuckCurveRescueTest is Test {
    PumpFactoryV1 internal factory;
    ProtocolController internal controller;
    MockMigrator internal migrator;

    address internal owner = makeAddr("owner");
    address internal dev = makeAddr("dev");
    address internal creator = makeAddr("creator");
    address internal trader = makeAddr("trader");
    address internal refundSink = makeAddr("refundSink");

    function setUp() public {
        controller = new ProtocolController(owner, dev, owner);
        migrator = new MockMigrator();
        factory = new PumpFactoryV1(address(controller), address(migrator));
        migrator.setFactory(address(factory));
        vm.deal(creator, 100 ether);
        vm.deal(trader, 100 ether);
    }

    function _curve() internal returns (address curve) {
        vm.prank(creator);
        (, curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Stuck", "STK", "ipfs://stuck", bytes32("stuck"), 0, block.timestamp + 1 hours
        );
    }

    function _graduatedCurve() internal returns (address curve) {
        curve = _curve();
        uint256 maxEth = BondingCurveV1(payable(curve)).maxBuyInput();
        vm.prank(trader);
        BondingCurveV1(payable(curve)).buy{value: maxEth}(0, block.timestamp + 1 hours);
    }

    function test_graduationTimestampRecorded() public {
        address curve = _curve();
        assertEq(BondingCurveV1(payable(curve)).graduationTimestamp(), 0);

        uint256 maxEth = BondingCurveV1(payable(curve)).maxBuyInput();
        vm.prank(trader);
        BondingCurveV1(payable(curve)).buy{value: maxEth}(0, block.timestamp + 1 hours);

        assertEq(BondingCurveV1(payable(curve)).graduationTimestamp(), uint64(block.timestamp));
    }

    function test_revert_whileStillTrading() public {
        address curve = _curve();
        vm.warp(block.timestamp + 400 days);

        vm.prank(owner);
        vm.expectRevert(ProtocolErrors.InvalidStatus.selector);
        BondingCurveV1(payable(curve)).rescueStuckEth(refundSink);
    }

    function test_revert_beforeDelayElapses() public {
        address curve = _graduatedCurve();
        uint256 unlocksAt = uint256(BondingCurveV1(payable(curve)).graduationTimestamp())
            + BondingCurveV1(payable(curve)).RESCUE_DELAY();

        vm.warp(unlocksAt - 1);
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(ProtocolErrors.RescueNotUnlocked.selector, unlocksAt));
        BondingCurveV1(payable(curve)).rescueStuckEth(refundSink);
    }

    function test_revert_callerWithoutAdminRole() public {
        address curve = _graduatedCurve();
        vm.warp(block.timestamp + 31 days);

        // DEV_ROLE is not enough; only DEFAULT_ADMIN_ROLE may rescue.
        vm.prank(dev);
        vm.expectRevert(ProtocolErrors.UnauthorizedCaller.selector);
        BondingCurveV1(payable(curve)).rescueStuckEth(refundSink);

        vm.prank(trader);
        vm.expectRevert(ProtocolErrors.UnauthorizedCaller.selector);
        BondingCurveV1(payable(curve)).rescueStuckEth(refundSink);
    }

    function test_revert_zeroRecipient() public {
        address curve = _graduatedCurve();
        vm.warp(block.timestamp + 31 days);

        vm.prank(owner);
        vm.expectRevert(ProtocolErrors.InvalidAddress.selector);
        BondingCurveV1(payable(curve)).rescueStuckEth(address(0));
    }

    function test_rescuePaysOutAndClosesTheCurve() public {
        address curve = _graduatedCurve();
        uint256 locked = BondingCurveV1(payable(curve)).getState().realEthReserve;
        assertGt(locked, 0);

        vm.warp(block.timestamp + 31 days);
        vm.prank(owner);
        uint256 amount = BondingCurveV1(payable(curve)).rescueStuckEth(refundSink);

        assertEq(amount, locked);
        assertEq(refundSink.balance, locked);
        assertEq(address(curve).balance, 0);

        BondingCurveV1.CurveState memory st = BondingCurveV1(payable(curve)).getState();
        assertEq(st.realEthReserve, 0);
        assertEq(uint256(st.status), uint256(BondingCurveV1.CurveStatus.Rescued));
    }

    /// @dev Once the ETH is out, the deposit ratio can no longer match the pool price, so migration
    ///      must stay closed forever.
    function test_migrateBlockedAfterRescue() public {
        address curve = _graduatedCurve();
        vm.warp(block.timestamp + 31 days);
        vm.prank(owner);
        BondingCurveV1(payable(curve)).rescueStuckEth(refundSink);

        vm.expectRevert(ProtocolErrors.CurveNotReadyForMigration.selector);
        BondingCurveV1(payable(curve)).migrate();

        vm.prank(trader);
        vm.expectRevert(ProtocolErrors.CurveNotTrading.selector);
        BondingCurveV1(payable(curve)).buy{value: 1 ether}(0, block.timestamp + 1 hours);
    }

    function test_rescueBlockedAfterSuccessfulMigration() public {
        address curve = _graduatedCurve();
        BondingCurveV1(payable(curve)).migrate();

        vm.warp(block.timestamp + 400 days);
        vm.prank(owner);
        vm.expectRevert(ProtocolErrors.InvalidStatus.selector);
        BondingCurveV1(payable(curve)).rescueStuckEth(refundSink);
    }

    /// @dev The whole point of the delay: a healthy migration always wins the race.
    function test_rescueCannotFrontRunHealthyMigration() public {
        address curve = _graduatedCurve();

        vm.prank(owner);
        vm.expectRevert();
        BondingCurveV1(payable(curve)).rescueStuckEth(refundSink);

        BondingCurveV1(payable(curve)).migrate();
        assertEq(
            uint256(BondingCurveV1(payable(curve)).getState().status), uint256(BondingCurveV1.CurveStatus.Migrated)
        );
    }
}
