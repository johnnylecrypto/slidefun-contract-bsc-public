// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {PumpFactoryV1} from "../../src/PumpFactoryV1.sol";
import {BondingCurveV1} from "../../src/BondingCurveV1.sol";
import {MemeTokenV1} from "../../src/MemeTokenV1.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";

/// @notice Fork E2E on deployed testnet (46630): create -> buy -> sell (no migrate).
contract TestnetTradeSmokeTest is Test {
    address internal constant FACTORY = 0x8C21Bc45a56BE164b70C297035cf4241c1750b41;

    address internal creator = makeAddr("creator");
    address internal trader = makeAddr("trader");

    function setUp() public {
        string memory rpc = vm.envOr("ROBINHOOD_TESTNET_RPC_URL", string("robinhood_testnet"));
        vm.createSelectFork(rpc);
    }

    function test_deployed_createBuySell() public {
        PumpFactoryV1 factory = PumpFactoryV1(FACTORY);
        uint256 deadline = block.timestamp + 1 hours;
        bytes32 salt = keccak256(abi.encodePacked("trade-smoke", block.timestamp));

        vm.deal(creator, 1 ether);
        vm.prank(creator);
        (address token, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "SlideTrade", "TRD", "ipfs://slidefun-trade-smoke", salt, 0, deadline
        );

        assertEq(factory.getCurve(token), curve);
        assertEq(BondingCurveV1(payable(curve)).pool(), address(0));

        BondingCurveV1.CurveState memory beforeBuy = BondingCurveV1(payable(curve)).getState();
        assertEq(uint256(beforeBuy.status), uint256(BondingCurveV1.CurveStatus.Trading));
        assertEq(beforeBuy.saleTokensRemaining, EconomicsConstants.BONDING_CURVE_AMOUNT);

        uint256 buyEth = 0.05 ether;
        vm.deal(trader, 1 ether);
        vm.startPrank(trader);
        uint256 tokensOut = BondingCurveV1(payable(curve)).buy{value: buyEth}(0, deadline);
        assertGt(tokensOut, 0);
        assertEq(MemeTokenV1(token).balanceOf(trader), tokensOut);

        BondingCurveV1.CurveState memory afterBuy = BondingCurveV1(payable(curve)).getState();
        assertGt(afterBuy.realEthReserve, 0);
        assertLt(afterBuy.saleTokensRemaining, EconomicsConstants.BONDING_CURVE_AMOUNT);
        assertEq(uint256(afterBuy.status), uint256(BondingCurveV1.CurveStatus.Trading));

        uint256 sellAmount = tokensOut / 2;
        MemeTokenV1(token).approve(curve, sellAmount);
        uint256 ethBefore = trader.balance;
        uint256 ethOut = BondingCurveV1(payable(curve)).sell(sellAmount, 0, deadline);
        vm.stopPrank();

        assertGt(ethOut, 0);
        assertEq(trader.balance, ethBefore + ethOut);
        assertEq(MemeTokenV1(token).balanceOf(trader), tokensOut - sellAmount);

        BondingCurveV1.CurveState memory afterSell = BondingCurveV1(payable(curve)).getState();
        assertLt(afterSell.realEthReserve, afterBuy.realEthReserve);
        assertGt(afterSell.saleTokensRemaining, afterBuy.saleTokensRemaining);
        assertEq(uint256(afterSell.status), uint256(BondingCurveV1.CurveStatus.Trading));

        emit log_named_address("token", token);
        emit log_named_address("curve", curve);
        emit log_named_uint("tokensOut", tokensOut);
        emit log_named_uint("ethOut", ethOut);
        emit log_named_uint("realEthReserve", afterSell.realEthReserve);
    }

    function test_deployed_createWithInitialBuyThenSell() public {
        PumpFactoryV1 factory = PumpFactoryV1(FACTORY);
        uint256 deadline = block.timestamp + 1 hours;
        bytes32 salt = keccak256(abi.encodePacked("initial-buy-smoke", block.timestamp));

        uint256 initialBuy = 0.02 ether;
        vm.deal(creator, 1 ether);
        vm.startPrank(creator);
        (address token, address curve) = factory.createToken{value: initialBuy}(
            "SlideInit", "INIT", "ipfs://slidefun-initial-buy", salt, 0, deadline
        );

        uint256 creatorTokens = MemeTokenV1(token).balanceOf(creator);
        assertGt(creatorTokens, 0);

        uint256 sellAmount = creatorTokens / 3;
        MemeTokenV1(token).approve(curve, sellAmount);
        uint256 ethOut = BondingCurveV1(payable(curve)).sell(sellAmount, 0, deadline);
        vm.stopPrank();

        assertGt(ethOut, 0);
        assertEq(MemeTokenV1(token).balanceOf(creator), creatorTokens - sellAmount);
        assertEq(uint256(BondingCurveV1(payable(curve)).getState().status), uint256(BondingCurveV1.CurveStatus.Trading));
    }
}
