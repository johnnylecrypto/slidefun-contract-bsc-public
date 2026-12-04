// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ProtocolErrors} from "../errors/ProtocolErrors.sol";

/// @title BondingCurveMath
/// @notice Virtual constant-product bonding curve math ported from slidefun-contract sale.rs.
library BondingCurveMath {
    uint256 internal constant BASIS_POINTS = 10_000;

    struct Reserves {
        uint256 virtualEthReserve;
        uint256 virtualTokenReserve;
        uint256 ethOffset;
        uint256 tokenOffset;
    }

    /// @notice Quote buy exact-in with partial fill when sale capacity is exceeded.
    function quoteBuyExactIn(Reserves memory reserves, uint256 feeBps, uint256 ethIn)
        internal
        pure
        returns (uint256 tokensOut, uint256 actualEthIn, uint256 fee)
    {
        if (ethIn == 0) revert ProtocolErrors.ZeroAmount();
        // Exactly the input below which the fee rounds down to zero (100 wei at 100 bps).
        if (ethIn * feeBps < BASIS_POINTS) revert ProtocolErrors.TradeTooSmall();

        actualEthIn = ethIn;
        (tokensOut, fee) = quoteAmountOut(ethIn, reserves.virtualEthReserve, reserves.virtualTokenReserve, feeBps, true);

        uint256 coinRemaining = reserves.virtualTokenReserve - reserves.tokenOffset;
        if (coinRemaining < tokensOut) {
            tokensOut = coinRemaining;
            (actualEthIn, fee) =
                quoteAmountIn(tokensOut, reserves.virtualEthReserve, reserves.virtualTokenReserve, feeBps, true);
        }

        if (tokensOut == 0 || fee == 0) revert ProtocolErrors.UnexpectedAmount();
    }

    /// @notice Quote sell exact-in with partial fill when ETH reserve is insufficient.
    function quoteSellExactIn(Reserves memory reserves, uint256 feeBps, uint256 tokenIn)
        internal
        pure
        returns (uint256 ethOut, uint256 actualTokenIn, uint256 fee)
    {
        if (tokenIn == 0) revert ProtocolErrors.ZeroAmount();

        actualTokenIn = tokenIn;
        (ethOut, fee) = quoteAmountOut(tokenIn, reserves.virtualTokenReserve, reserves.virtualEthReserve, feeBps, false);

        uint256 paymentRemaining = reserves.virtualEthReserve - reserves.ethOffset;
        if (paymentRemaining < ethOut + fee) {
            ethOut = (paymentRemaining * (BASIS_POINTS - feeBps)) / BASIS_POINTS;
            (actualTokenIn, fee) =
                quoteAmountIn(ethOut, reserves.virtualTokenReserve, reserves.virtualEthReserve, feeBps, false);
        }

        if (ethOut == 0 || fee == 0) revert ProtocolErrors.UnexpectedAmount();
    }

    /// @dev Port of quote_amount_out_ from sale.rs
    function quoteAmountOut(uint256 amountIn, uint256 reserveIn, uint256 reserveOut, uint256 feeBps, bool isBuy)
        internal
        pure
        returns (uint256 amountOut, uint256 fee)
    {
        if (isBuy) {
            fee = (amountIn * feeBps) / BASIS_POINTS;
            uint256 amountInWithoutFee = amountIn - fee;
            amountOut = (amountInWithoutFee * reserveOut) / (reserveIn + amountInWithoutFee);
        } else {
            uint256 amountOutWithFee = (amountIn * reserveOut) / (reserveIn + amountIn);
            fee = (amountOutWithFee * feeBps) / BASIS_POINTS + 1;
            // Without this the subtraction underflows into an arithmetic panic on dust sells.
            if (amountOutWithFee <= fee) revert ProtocolErrors.TradeTooSmall();
            amountOut = amountOutWithFee - fee;
        }
    }

    /// @dev Port of quote_amount_in_ from sale.rs
    function quoteAmountIn(uint256 amountOut, uint256 reserveIn, uint256 reserveOut, uint256 feeBps, bool isBuy)
        internal
        pure
        returns (uint256 amountIn, uint256 fee)
    {
        if (isBuy) {
            uint256 amountInWithoutFee = (reserveIn * amountOut) / (reserveOut - amountOut) + 1;
            fee = (amountInWithoutFee * feeBps) / (BASIS_POINTS - feeBps);
            amountIn = amountInWithoutFee + fee;
        } else {
            fee = (amountOut * feeBps) / (BASIS_POINTS - feeBps);
            uint256 amountOutWithoutFee = amountOut + fee;
            amountIn = (amountOutWithoutFee * reserveIn) / (reserveOut - amountOutWithoutFee) + 1;
        }
    }

    function saleTokensRemaining(Reserves memory reserves) internal pure returns (uint256) {
        return reserves.virtualTokenReserve - reserves.tokenOffset;
    }

    function maxBuyEthIn(Reserves memory reserves, uint256 feeBps) internal pure returns (uint256 ethIn) {
        uint256 remaining = saleTokensRemaining(reserves);
        if (remaining == 0) return 0;
        (ethIn,) = quoteAmountIn(remaining, reserves.virtualEthReserve, reserves.virtualTokenReserve, feeBps, true);
    }
}
