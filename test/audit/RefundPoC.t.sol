// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console2} from "forge-std/Test.sol";
import {PumpFactoryV1} from "../../src/PumpFactoryV1.sol";
import {BondingCurveV1} from "../../src/BondingCurveV1.sol";
import {ProtocolController} from "../../src/ProtocolController.sol";
import {MockMigrator} from "../mocks/MockMigrator.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";

/// @notice Regression guard for H-01. createToken() with an initial buy above curve capacity used
///         to revert, because initialBuyFor() sent the partial-fill refund to msg.sender - the
///         factory - which declares no receive()/fallback(). The refund now goes to `recipient`.
contract RefundPoC is Test {
    PumpFactoryV1 internal factory;
    ProtocolController internal controller;
    MockMigrator internal migrator;

    address internal admin = makeAddr("admin");
    address internal creator = makeAddr("creator");

    function setUp() public {
        controller = new ProtocolController(admin, admin, admin);
        migrator = new MockMigrator();
        factory = new PumpFactoryV1(address(controller), address(migrator));
        migrator.setFactory(address(factory));
        vm.deal(creator, 1000 ether);
    }

    /// @dev The reason the refund must never target the factory.
    function test_H01_factoryCannotReceiveBareEth() public {
        vm.deal(address(this), 1 ether);
        (bool ok,) = address(factory).call{value: 1}("");
        assertFalse(ok, "factory declares no receive()/fallback()");
    }

    /// @dev Curve capacity at grad=3 ether is ~3.03 ETH gross. Sending far more as the
    ///      bundled initial buy triggers the partial-fill refund branch.
    function test_H01_createTokenSucceedsWhenInitialBuyExceedsCapacity() public {
        uint256 fee = EconomicsConstants.DEFAULT_CREATION_FEE;
        uint256 oversized = 50 ether; // >> ~3.03 ETH capacity
        uint256 balanceBefore = creator.balance;

        vm.prank(creator);
        (, address curve) = factory.createToken{value: fee + oversized}(
            "Over", "OVR", "ipfs://x", bytes32("salt-over"), 0, block.timestamp + 1 hours
        );

        uint256 spent = balanceBefore - creator.balance;
        console2.log("creator spent (wei)", spent);
        assertLt(spent, fee + 4 ether, "unspent ETH must be refunded to the creator");
        assertEq(address(factory).balance, 0, "factory must not retain ETH");

        BondingCurveV1.CurveState memory st = BondingCurveV1(payable(curve)).getState();
        assertEq(uint256(st.status), uint256(BondingCurveV1.CurveStatus.GraduationPending));
    }

    /// @dev Control: an initial buy within capacity succeeds, so the revert above is
    ///      specifically the refund path and not a generic failure.
    function test_H01_control_withinCapacitySucceeds() public {
        uint256 fee = EconomicsConstants.DEFAULT_CREATION_FEE;

        vm.prank(creator);
        (address token, address curve) = factory.createToken{value: fee + 1 ether}(
            "Ok", "OK", "ipfs://x", bytes32("salt-ok"), 0, block.timestamp + 1 hours
        );
        assertTrue(token != address(0) && curve != address(0));
        BondingCurveV1.CurveState memory st = BondingCurveV1(payable(curve)).getState();
        console2.log("realEthReserve after 1 ETH initial buy", st.realEthReserve);
        assertGt(st.realEthReserve, 0);
    }

    /// @dev Every amount around the capacity boundary must now go through; anything above ~3.03 ETH
    ///      previously reverted in the refund branch.
    function test_H01_refundBoundaryNoLongerReverts() public {
        uint256 fee = EconomicsConstants.DEFAULT_CREATION_FEE;
        uint256[5] memory amts =
            [uint256(3 ether), uint256(3.02 ether), uint256(3.03 ether), uint256(3.05 ether), uint256(4 ether)];
        for (uint256 i = 0; i < amts.length; i++) {
            uint256 amt = amts[i];
            vm.prank(creator);
            factory.createToken{value: fee + amt}("B", "B", "ipfs://x", bytes32(i + 900), 0, block.timestamp + 1 hours);
            console2.log("initialBuy OK (wei)", amt);
        }
    }
}
