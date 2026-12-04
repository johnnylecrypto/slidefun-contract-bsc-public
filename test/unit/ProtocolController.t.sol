// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ProtocolController} from "../../src/ProtocolController.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";
import {ProtocolErrors} from "../../src/errors/ProtocolErrors.sol";

contract ProtocolControllerTest is Test {
    ProtocolController internal controller;

    address internal owner = makeAddr("owner");
    address internal dev = makeAddr("dev");
    address internal stranger = makeAddr("stranger");

    function setUp() public {
        controller = new ProtocolController(owner, dev, owner);
    }

    function test_defaultConfig() public view {
        (uint256 creationFee, uint256 tradeFeeBps, uint256 graduationEthThreshold, bool paused) =
            controller.getProtocolConfig();

        assertEq(creationFee, EconomicsConstants.DEFAULT_CREATION_FEE);
        assertEq(tradeFeeBps, EconomicsConstants.DEFAULT_TRADE_FEE_BPS);
        assertEq(graduationEthThreshold, EconomicsConstants.DEFAULT_GRADUATION_ETH_THRESHOLD);
        assertFalse(paused);
        assertEq(controller.protocolFeeRecipient(), owner);
    }

    function test_devCanUpdateFeesAndUnpause() public {
        vm.startPrank(dev);
        controller.setCreationFee(0.002 ether);
        controller.setTradeFeeBps(150);
        controller.setGraduationEthThreshold(4 ether);
        controller.pause();
        controller.unpause();
        vm.stopPrank();

        assertEq(controller.creationFee(), 0.002 ether);
        assertEq(controller.tradeFeeBps(), 150);
        assertEq(controller.graduationEthThreshold(), 4 ether);
        assertFalse(controller.isPaused());
    }

    function test_ownerCanSetFeeRecipient() public {
        address newRecipient = makeAddr("recipient");
        vm.prank(owner);
        controller.setProtocolFeeRecipient(newRecipient);
        assertEq(controller.protocolFeeRecipient(), newRecipient);
    }

    function test_strangerCannotSetFees() public {
        vm.prank(stranger);
        vm.expectRevert();
        controller.setTradeFeeBps(200);
    }

    function test_strangerCannotUnpause() public {
        vm.prank(dev);
        controller.pause();

        vm.prank(stranger);
        vm.expectRevert();
        controller.unpause();
    }

    function test_devCannotSetFeeRecipient() public {
        vm.prank(dev);
        vm.expectRevert();
        controller.setProtocolFeeRecipient(makeAddr("x"));
    }

    function test_revert_zeroCreationFee() public {
        vm.prank(dev);
        vm.expectRevert(ProtocolErrors.ZeroAmount.selector);
        controller.setCreationFee(0);
    }

    function test_revert_invalidTradeFeeBps() public {
        vm.prank(dev);
        vm.expectRevert(ProtocolErrors.FeeTooHigh.selector);
        controller.setTradeFeeBps(10_000);
    }

    /// @dev M-02: the ceiling bounds what a compromised DEV_ROLE key can extract.
    function test_tradeFeeBpsCeiling() public {
        assertEq(EconomicsConstants.MAX_TRADE_FEE_BPS, 1000, "10%");

        vm.prank(dev);
        controller.setTradeFeeBps(EconomicsConstants.MAX_TRADE_FEE_BPS);
        assertEq(controller.tradeFeeBps(), EconomicsConstants.MAX_TRADE_FEE_BPS);

        vm.prank(dev);
        vm.expectRevert(ProtocolErrors.FeeTooHigh.selector);
        controller.setTradeFeeBps(EconomicsConstants.MAX_TRADE_FEE_BPS + 1);
    }

    function test_revert_zeroTradeFeeBps() public {
        vm.prank(dev);
        vm.expectRevert(ProtocolErrors.FeeTooHigh.selector);
        controller.setTradeFeeBps(0);
    }
}
