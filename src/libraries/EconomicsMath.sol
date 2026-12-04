// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {EconomicsConstants} from "./EconomicsConstants.sol";

/// @title EconomicsMath
/// @notice Per-token economics derived from graduation threshold and active protocol config.
library EconomicsMath {
    function ethOffset(uint256 graduationEthThreshold) internal pure returns (uint256) {
        return graduationEthThreshold / 3;
    }

    function virtualEthReserveInit(uint256 graduationEthThreshold) internal pure returns (uint256) {
        return ethOffset(graduationEthThreshold);
    }

    function virtualTokenReserveInit() internal pure returns (uint256) {
        return EconomicsConstants.BONDING_CURVE_AMOUNT + EconomicsConstants.TOKEN_OFFSET;
    }

    function endMarketCapEth(uint256 graduationEthThreshold) internal pure returns (uint256) {
        return (EconomicsConstants.TOTAL_SUPPLY * 4 * graduationEthThreshold) / EconomicsConstants.BONDING_CURVE_AMOUNT;
    }

    /// @dev sqrt(meme/WETH) * 2^96 at terminal price; tokensPerEth = bondingCurveAmount / (4 * graduationEthThreshold).
    function terminalSqrtPriceX96(uint256 graduationEthThreshold) internal pure returns (uint160) {
        return uint160(
            Math.sqrt(
                Math.mulDiv(EconomicsConstants.BONDING_CURVE_AMOUNT, uint256(1) << 192, 4 * graduationEthThreshold)
            )
        );
    }

    function configHash(uint256 creationFee, uint256 tradeFeeBps, uint256 graduationEthThreshold)
        internal
        pure
        returns (bytes32)
    {
        return keccak256(
            abi.encode(
                EconomicsConstants.TOTAL_SUPPLY,
                EconomicsConstants.BONDING_CURVE_AMOUNT,
                EconomicsConstants.LIQUIDITY_ALLOCATION,
                EconomicsConstants.TOKEN_OFFSET,
                ethOffset(graduationEthThreshold),
                graduationEthThreshold,
                creationFee,
                tradeFeeBps,
                EconomicsConstants.TO_DEX_LIQUIDITY_BPS
            )
        );
    }
}
