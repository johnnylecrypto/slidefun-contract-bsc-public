// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {BondingCurveMath} from "../../src/libraries/BondingCurveMath.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";
import {EconomicsMath} from "../../src/libraries/EconomicsMath.sol";

/// @notice Reference math mirroring slidefun-contract sale.rs for parity checks.
library SolReferenceMath {
    uint256 internal constant BASIS_POINTS = 10_000;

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
            amountOut = amountOutWithFee - fee;
        }
    }

    function quoteBuyExactIn(
        uint256 virtualEth,
        uint256 virtualToken,
        uint256 ethOffset,
        uint256 tokenOffset,
        uint256 feeBps,
        uint256 ethIn
    ) internal pure returns (uint256 tokensOut, uint256 actualEthIn, uint256 fee) {
        actualEthIn = ethIn;
        (tokensOut, fee) = quoteAmountOut(ethIn, virtualEth, virtualToken, feeBps, true);
        uint256 coinRemaining = virtualToken - tokenOffset;
        if (coinRemaining < tokensOut) {
            tokensOut = coinRemaining;
            uint256 amountInWithoutFee = (virtualEth * tokensOut) / (virtualToken - tokensOut) + 1;
            fee = (amountInWithoutFee * feeBps) / (BASIS_POINTS - feeBps);
            actualEthIn = amountInWithoutFee + fee;
        }
    }
}

contract DifferentialMathTest is Test {
    uint256 internal constant GRAD = EconomicsConstants.DEFAULT_GRADUATION_ETH_THRESHOLD;

    function test_parity_initialBuyVectors() public pure {
        uint256[5] memory inputs = [uint256(0.001 ether), 0.1 ether, 1 ether, 10 ether, 100 ether];

        uint256 virtualEth = EconomicsMath.virtualEthReserveInit(GRAD);
        uint256 virtualToken = EconomicsMath.virtualTokenReserveInit();
        uint256 ethOffset = EconomicsMath.ethOffset(GRAD);
        uint256 tokenOffset = EconomicsConstants.TOKEN_OFFSET;

        for (uint256 i = 0; i < inputs.length; i++) {
            BondingCurveMath.Reserves memory reserves = BondingCurveMath.Reserves({
                virtualEthReserve: virtualEth,
                virtualTokenReserve: virtualToken,
                ethOffset: ethOffset,
                tokenOffset: tokenOffset
            });

            (uint256 evmOut, uint256 evmEthIn, uint256 evmFee) =
                BondingCurveMath.quoteBuyExactIn(reserves, 100, inputs[i]);

            (uint256 solOut, uint256 solEthIn, uint256 solFee) =
                SolReferenceMath.quoteBuyExactIn(virtualEth, virtualToken, ethOffset, tokenOffset, 100, inputs[i]);

            assertEq(evmOut, solOut, "tokensOut mismatch");
            assertEq(evmEthIn, solEthIn, "ethIn mismatch");
            assertEq(evmFee, solFee, "fee mismatch");
        }
    }
}
