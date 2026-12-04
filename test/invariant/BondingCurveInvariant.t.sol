// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";

import {BondingCurveMath} from "../../src/libraries/BondingCurveMath.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";
import {EconomicsMath} from "../../src/libraries/EconomicsMath.sol";

contract BondingCurveHandler is Test {
    BondingCurveMath.Reserves public reserves;
    uint256 public totalSold;

    constructor() {
        uint256 grad = EconomicsConstants.DEFAULT_GRADUATION_ETH_THRESHOLD;
        reserves = BondingCurveMath.Reserves({
            virtualEthReserve: EconomicsMath.virtualEthReserveInit(grad),
            virtualTokenReserve: EconomicsMath.virtualTokenReserveInit(),
            ethOffset: EconomicsMath.ethOffset(grad),
            tokenOffset: EconomicsConstants.TOKEN_OFFSET
        });
    }

    function buy(uint96 ethIn) external {
        if (ethIn < 1000) return;
        (uint256 tokensOut, uint256 actualEthIn, uint256 fee) = BondingCurveMath.quoteBuyExactIn(reserves, 100, ethIn);
        uint256 netEth = actualEthIn - fee;
        reserves.virtualEthReserve += netEth;
        reserves.virtualTokenReserve -= tokensOut;
        totalSold += tokensOut;
    }

    function sell(uint96 tokenIn) external {
        if (tokenIn == 0 || tokenIn > totalSold) return;
        (uint256 ethOut,, uint256 fee) = BondingCurveMath.quoteSellExactIn(reserves, 100, tokenIn);
        reserves.virtualTokenReserve += tokenIn;
        reserves.virtualEthReserve -= ethOut + fee;
        totalSold -= tokenIn;
    }

    function virtualTokenReserve() external view returns (uint256) {
        return reserves.virtualTokenReserve;
    }

    function tokenOffset() external view returns (uint256) {
        return reserves.tokenOffset;
    }
}

contract BondingCurveInvariantTest is StdInvariant, Test {
    BondingCurveHandler public handler;

    function setUp() public {
        handler = new BondingCurveHandler();
        targetContract(address(handler));
    }

    function invariant_saleNeverExceedsAllocation() public view {
        assertLe(handler.totalSold(), EconomicsConstants.BONDING_CURVE_AMOUNT);
    }

    function invariant_virtualTokenAboveOffset() public view {
        assertGe(handler.virtualTokenReserve(), handler.tokenOffset());
    }
}
