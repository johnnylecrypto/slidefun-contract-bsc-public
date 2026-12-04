// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console2} from "forge-std/Test.sol";
import {PumpFactoryV1} from "../../src/PumpFactoryV1.sol";
import {BondingCurveV1} from "../../src/BondingCurveV1.sol";
import {ProtocolController} from "../../src/ProtocolController.sol";
import {MockMigrator} from "../mocks/MockMigrator.sol";
import {ProtocolErrors} from "../../src/errors/ProtocolErrors.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @notice Documents M-01. Once a curve reaches GraduationPending, buy() and sell() are both
///         permanently disabled by `whenTrading` and the only exit is migrate(). C-01 and H-02 are
///         fixed, but any future failure of migrate() still strands every holder's ETH because the
///         curve exposes no admin rescue path at all.
contract StuckFundsPoC is Test {
    PumpFactoryV1 internal factory;
    ProtocolController internal controller;
    MockMigrator internal migrator;

    address internal admin = makeAddr("admin");
    address internal creator = makeAddr("creator");
    address internal trader = makeAddr("trader");

    function setUp() public {
        controller = new ProtocolController(admin, admin, admin);
        migrator = new MockMigrator();
        factory = new PumpFactoryV1(address(controller), address(migrator));
        migrator.setFactory(address(factory));
        vm.deal(creator, 100 ether);
        vm.deal(trader, 100 ether);
    }

    function _graduatedCurve() internal returns (address token, address curve) {
        vm.prank(creator);
        (token, curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Stuck", "STK", "ipfs://x", bytes32("stuck"), 0, block.timestamp + 1 hours
        );

        // Trader buys in below capacity, then pushes the curve over the threshold.
        vm.prank(trader);
        BondingCurveV1(payable(curve)).buy{value: 1 ether}(0, block.timestamp + 1 hours);

        uint256 maxEth = BondingCurveV1(payable(curve)).maxBuyInput();
        vm.prank(trader);
        BondingCurveV1(payable(curve)).buy{value: maxEth}(0, block.timestamp + 1 hours);
    }

    function test_C01impact_tradingFrozenOnceGraduationPending() public {
        (address token, address curve) = _graduatedCurve();

        BondingCurveV1.CurveState memory st = BondingCurveV1(payable(curve)).getState();
        assertEq(uint256(st.status), uint256(BondingCurveV1.CurveStatus.GraduationPending));
        console2.log("status = GraduationPending, realEthReserve locked:", st.realEthReserve);
        console2.log("trader token balance:", IERC20(token).balanceOf(trader));

        // Holder can no longer exit via the curve.
        uint256 bal = IERC20(token).balanceOf(trader);
        vm.startPrank(trader);
        IERC20(token).approve(curve, bal);
        vm.expectRevert(ProtocolErrors.CurveNotTrading.selector);
        BondingCurveV1(payable(curve)).sell(bal, 0, block.timestamp + 1 hours);
        vm.stopPrank();

        // And cannot buy either.
        vm.prank(trader);
        vm.expectRevert(ProtocolErrors.CurveNotTrading.selector);
        BondingCurveV1(payable(curve)).buy{value: 1 ether}(0, block.timestamp + 1 hours);

        // Pausing does not help: there is no admin rescue on the curve at all.
        console2.log("ETH held by curve contract:", address(curve).balance);
        assertGt(address(curve).balance, 0);
    }
}
