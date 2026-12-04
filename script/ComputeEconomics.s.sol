// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {EconomicsConstants} from "../src/libraries/EconomicsConstants.sol";
import {EconomicsMath} from "../src/libraries/EconomicsMath.sol";

/// @title ComputeEconomics
/// @notice Logs economics parameters for the active V1 configuration.
contract ComputeEconomics is Script {
    function run() external pure {
        uint256 grad = EconomicsConstants.DEFAULT_GRADUATION_ETH_THRESHOLD;
        uint256 creationFee = EconomicsConstants.DEFAULT_CREATION_FEE;
        uint256 tradeFeeBps = EconomicsConstants.DEFAULT_TRADE_FEE_BPS;

        console2.log("TOTAL_SUPPLY", EconomicsConstants.TOTAL_SUPPLY);
        console2.log("BONDING_CURVE_AMOUNT", EconomicsConstants.BONDING_CURVE_AMOUNT);
        console2.log("LIQUIDITY_ALLOCATION", EconomicsConstants.LIQUIDITY_ALLOCATION);
        console2.log("TOKEN_OFFSET", EconomicsConstants.TOKEN_OFFSET);
        console2.log("ETH_OFFSET", EconomicsMath.ethOffset(grad));
        console2.log("VIRTUAL_TOKEN_RESERVE_INIT", EconomicsMath.virtualTokenReserveInit());
        console2.log("VIRTUAL_ETH_RESERVE_INIT", EconomicsMath.virtualEthReserveInit(grad));
        console2.log("GRADUATION_ETH_THRESHOLD", grad);
        console2.log("END_MARKET_CAP_ETH", EconomicsMath.endMarketCapEth(grad));
        console2.log("CREATION_FEE", creationFee);
        console2.log("TRADE_FEE_BPS", tradeFeeBps);
        console2.log("TO_DEX_LIQUIDITY_BPS", EconomicsConstants.TO_DEX_LIQUIDITY_BPS);
        console2.log("UNISWAP_V3_FEE", EconomicsConstants.UNISWAP_V3_FEE);
        console2.logBytes32(EconomicsMath.configHash(creationFee, tradeFeeBps, grad));

        uint256 tokensPerEth = EconomicsConstants.BONDING_CURVE_AMOUNT / (4 * grad);
        console2.log("TOKENS_PER_ETH_AT_GRADUATION", tokensPerEth);
        console2.log("TERMINAL_SQRT_PRICE_X96", uint256(EconomicsMath.terminalSqrtPriceX96(grad)));
        console2.log("sqrtPrice encodes sqrt(meme/WETH); migrator orients for token0/token1 order");
    }
}
