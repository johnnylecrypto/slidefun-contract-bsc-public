// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title EconomicsConstants
/// @notice Immutable supply and curve-shape constants for V1.
library EconomicsConstants {
    uint256 internal constant BASIS_POINTS = 10_000;

    uint256 internal constant TOTAL_SUPPLY = 1_000_000_000 ether;
    uint256 internal constant BONDING_CURVE_AMOUNT = 800_000_000 ether;
    uint256 internal constant LIQUIDITY_ALLOCATION = 200_000_000 ether;

    /// @dev tokenOffset = bondingCurveAmount / 3
    uint256 internal constant TOKEN_OFFSET = BONDING_CURVE_AMOUNT / 3;

    uint256 internal constant TO_DEX_LIQUIDITY_BPS = 9500;

    uint24 internal constant UNISWAP_V3_FEE = 10_000; // 1% fee tier on Uniswap v3

    /// @dev Max |currentSqrtPrice - expected| / expected allowed at migrate (0.5% on sqrt ≈ ~1% on price).
    uint256 internal constant MIGRATION_SQRT_PRICE_TOLERANCE_BPS = 50;

    /// @dev Require mint to consume at least (10000 - this) bps of each desired amount.
    uint256 internal constant MIGRATION_MINT_SLIPPAGE_BPS = 50;

    /// @dev Default protocol config at deploy time (mutable via ProtocolController).
    uint256 internal constant DEFAULT_CREATION_FEE = 0.001 ether;
    uint256 internal constant DEFAULT_TRADE_FEE_BPS = 100;

    /// @dev Hard ceiling on tradeFeeBps (10%). Bounds what a compromised DEV_ROLE key can extract;
    ///      without it any value below BASIS_POINTS was accepted, so 99.99% was reachable.
    uint256 internal constant MAX_TRADE_FEE_BPS = 1000;

    uint256 internal constant DEFAULT_GRADUATION_ETH_THRESHOLD = 3 ether;
}
