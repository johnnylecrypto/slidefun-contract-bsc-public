// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {BondingCurveMath} from "../../src/libraries/BondingCurveMath.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";
import {EconomicsMath} from "../../src/libraries/EconomicsMath.sol";
import {ProtocolErrors} from "../../src/errors/ProtocolErrors.sol";

/// @dev Library reverts happen at the same call depth as the test, which vm.expectRevert cannot see,
///      so the revert cases go through an external call.
contract MathHarness {
    function quoteBuyExactIn(BondingCurveMath.Reserves memory reserves, uint256 feeBps, uint256 ethIn)
        external
        pure
        returns (uint256, uint256, uint256)
    {
        return BondingCurveMath.quoteBuyExactIn(reserves, feeBps, ethIn);
    }

    function quoteSellExactIn(BondingCurveMath.Reserves memory reserves, uint256 feeBps, uint256 tokenIn)
        external
        pure
        returns (uint256, uint256, uint256)
    {
        return BondingCurveMath.quoteSellExactIn(reserves, feeBps, tokenIn);
    }
}

contract BondingCurveMathTest is Test {
    uint256 internal constant FEE_BPS = 100;
    uint256 internal constant GRAD = EconomicsConstants.DEFAULT_GRADUATION_ETH_THRESHOLD;

    function _reserves() internal pure returns (BondingCurveMath.Reserves memory) {
        return BondingCurveMath.Reserves({
            virtualEthReserve: EconomicsMath.virtualEthReserveInit(GRAD),
            virtualTokenReserve: EconomicsMath.virtualTokenReserveInit(),
            ethOffset: EconomicsMath.ethOffset(GRAD),
            tokenOffset: EconomicsConstants.TOKEN_OFFSET
        });
    }

    function test_quoteBuyExactIn_small() public pure {
        BondingCurveMath.Reserves memory reserves = BondingCurveMath.Reserves({
            virtualEthReserve: EconomicsMath.virtualEthReserveInit(GRAD),
            virtualTokenReserve: EconomicsMath.virtualTokenReserveInit(),
            ethOffset: EconomicsMath.ethOffset(GRAD),
            tokenOffset: EconomicsConstants.TOKEN_OFFSET
        });
        (uint256 tokensOut, uint256 actualEthIn, uint256 fee) =
            BondingCurveMath.quoteBuyExactIn(reserves, FEE_BPS, 1 ether);
        assertGt(tokensOut, 0);
        assertGt(fee, 0);
        assertEq(actualEthIn, 1 ether);
        assertGt(tokensOut, 10_000_000 ether);
    }

    function test_quoteSellRoundTrip_notProfitable() public pure {
        BondingCurveMath.Reserves memory reserves = _reserves();
        (uint256 tokensOut,,) = BondingCurveMath.quoteBuyExactIn(reserves, FEE_BPS, 1 ether);

        reserves.virtualEthReserve += 1 ether - ((1 ether * FEE_BPS) / 10_000);
        reserves.virtualTokenReserve -= tokensOut;

        (uint256 ethOut,,) = BondingCurveMath.quoteSellExactIn(reserves, FEE_BPS, tokensOut);
        assertLt(ethOut, 1 ether);
    }

    function test_partialFillAtCapacity() public pure {
        BondingCurveMath.Reserves memory reserves = _reserves();
        uint256 maxEth = BondingCurveMath.maxBuyEthIn(reserves, FEE_BPS);
        (uint256 tokensOut,,) = BondingCurveMath.quoteBuyExactIn(reserves, FEE_BPS, maxEth * 2);
        assertEq(tokensOut, EconomicsConstants.BONDING_CURVE_AMOUNT);
    }

    function test_maxBuyInput_matchesCapacity() public pure {
        BondingCurveMath.Reserves memory reserves = _reserves();
        uint256 maxEth = BondingCurveMath.maxBuyEthIn(reserves, FEE_BPS);
        (uint256 tokensOut,,) = BondingCurveMath.quoteBuyExactIn(reserves, FEE_BPS, maxEth);
        assertEq(tokensOut, EconomicsConstants.BONDING_CURVE_AMOUNT);
    }

    function testFuzz_buyNeverExceedsSaleAllocation(uint96 ethIn) public pure {
        if (ethIn < 1000) return;
        BondingCurveMath.Reserves memory reserves = _reserves();
        (uint256 tokensOut,,) = BondingCurveMath.quoteBuyExactIn(reserves, FEE_BPS, ethIn);
        assertLe(tokensOut, EconomicsConstants.BONDING_CURVE_AMOUNT);
    }

    /// @dev L-02: dust trades used to surface as UnexpectedAmount on buy and as an arithmetic panic
    ///      on sell. Both now give a named error naming the actual problem.
    function test_revert_buyBelowMinimumTradeSize() public {
        MathHarness h = new MathHarness();
        BondingCurveMath.Reserves memory reserves = _reserves();

        vm.expectRevert(ProtocolErrors.TradeTooSmall.selector);
        h.quoteBuyExactIn(reserves, FEE_BPS, 99);

        // 100 wei at 100 bps is the smallest input whose fee does not round to zero.
        (uint256 tokensOut,, uint256 fee) = h.quoteBuyExactIn(reserves, FEE_BPS, 100);
        assertGt(tokensOut, 0);
        assertEq(fee, 1);
    }

    function test_revert_sellBelowMinimumTradeSize() public {
        MathHarness h = new MathHarness();
        BondingCurveMath.Reserves memory reserves = _reserves();

        vm.expectRevert(ProtocolErrors.TradeTooSmall.selector);
        h.quoteSellExactIn(reserves, FEE_BPS, 1);
    }

    function test_revert_zeroAmountsStillReportZeroAmount() public {
        MathHarness h = new MathHarness();
        BondingCurveMath.Reserves memory reserves = _reserves();

        vm.expectRevert(ProtocolErrors.ZeroAmount.selector);
        h.quoteBuyExactIn(reserves, FEE_BPS, 0);

        vm.expectRevert(ProtocolErrors.ZeroAmount.selector);
        h.quoteSellExactIn(reserves, FEE_BPS, 0);
    }
}
