// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console2} from "forge-std/Test.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";
import {EconomicsMath} from "../../src/libraries/EconomicsMath.sol";

/// @notice Regression guard for C-01. migrate() used to hand the pool 100% of the liquidity
///         allocation against only 95% of the ETH - a 5.26% ratio error that
///         NonfungiblePositionManager.mint() rejected against its own 0.5% amountMin guard,
///         reverting every graduation. Both sides are now scaled by TO_DEX_LIQUIDITY_BPS.
///
/// For a full-range v3 position the pool consumes token0:token1 in the exact ratio implied by the
/// current sqrt price. The side that is over-supplied relative to that ratio is only partially
/// consumed. This is independent of which token sorts as token0, so the checks below work in ratio
/// space and need no tick-bound approximation.
contract MigrationRatioPoC is Test {
    /// @dev Mirrors the amounts BondingCurveV1.migrate() forwards to the migrator.
    function _dexAmounts(uint256 grad) internal pure returns (uint256 dexEth, uint256 dexTokens) {
        uint256 realEth = grad; // curve graduates at ~= threshold
        uint256 listingFee = (realEth * (EconomicsConstants.BASIS_POINTS - EconomicsConstants.TO_DEX_LIQUIDITY_BPS))
            / EconomicsConstants.BASIS_POINTS;
        dexEth = realEth - listingFee;
        dexTokens = (EconomicsConstants.LIQUIDITY_ALLOCATION * EconomicsConstants.TO_DEX_LIQUIDITY_BPS)
            / EconomicsConstants.BASIS_POINTS;
    }

    function _consumedBps(uint256 grad) internal pure returns (uint256) {
        (uint256 dexEth, uint256 dexTokens) = _dexAmounts(grad);
        uint160 sqrtP = EconomicsMath.terminalSqrtPriceX96(grad);
        uint256 poolTokensPerEth = (uint256(sqrtP) * uint256(sqrtP)) >> 192;
        return ((dexEth * poolTokensPerEth) * EconomicsConstants.BASIS_POINTS) / dexTokens;
    }

    function test_C01_depositRatioMatchesInitialisationPrice() public pure {
        uint256 grad = 3 ether;
        (uint256 dexEth, uint256 dexTokens) = _dexAmounts(grad);

        uint160 sqrtP = EconomicsMath.terminalSqrtPriceX96(grad);
        uint256 poolTokensPerEth = (uint256(sqrtP) * uint256(sqrtP)) >> 192;
        uint256 suppliedTokensPerEth = dexTokens / dexEth;
        uint256 tokensConsumed = dexEth * poolTokensPerEth;
        uint256 tokenMin =
            (dexTokens * (EconomicsConstants.BASIS_POINTS - EconomicsConstants.MIGRATION_MINT_SLIPPAGE_BPS))
                / EconomicsConstants.BASIS_POINTS;

        console2.log("dexEth deposited           ", dexEth);
        console2.log("dexTokens supplied         ", dexTokens);
        console2.log("pool ratio  tokens/ETH     ", poolTokensPerEth);
        console2.log("supplied    tokens/ETH     ", suppliedTokensPerEth);
        console2.log("tokens the pool consumes   ", tokensConsumed);
        console2.log("amountMin required (99.5%) ", tokenMin);
        console2.log("consumed / desired  (bps)  ", _consumedBps(grad));

        assertEq(suppliedTokensPerEth, poolTokensPerEth, "supplied ratio must match the pool price");
        assertGe(tokensConsumed, tokenMin, "mint() must satisfy its own amountMin guard");
    }

    /// @dev The old shortfall was exactly TO_DEX_LIQUIDITY_BPS regardless of threshold. Both sides
    ///      are now scaled together, so consumption clears the guard at every threshold.
    function test_C01_ratioHoldsAcrossThresholds() public pure {
        uint256[4] memory grads = [uint256(1 ether), uint256(3 ether), uint256(10 ether), uint256(100 ether)];
        uint256 required = EconomicsConstants.BASIS_POINTS - EconomicsConstants.MIGRATION_MINT_SLIPPAGE_BPS;
        for (uint256 i = 0; i < grads.length; i++) {
            uint256 consumedBps = _consumedBps(grads[i]);
            console2.log("grad(wei)", grads[i]);
            console2.log("   consumed bps (>= 9950)", consumedBps);
            assertGe(consumedBps, required);
        }
    }
}
