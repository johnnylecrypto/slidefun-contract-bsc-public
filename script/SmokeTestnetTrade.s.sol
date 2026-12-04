// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {stdJson} from "forge-std/StdJson.sol";

import {PumpFactoryV1} from "../src/PumpFactoryV1.sol";
import {BondingCurveV1} from "../src/BondingCurveV1.sol";
import {MemeTokenV1} from "../src/MemeTokenV1.sol";
import {EconomicsConstants} from "../src/libraries/EconomicsConstants.sol";
import {ConfigReader} from "./lib/ConfigReader.sol";

/// @notice Live testnet smoke: create -> buy -> sell (no migrate). Uses small ETH amounts (~0.01 ETH total).
contract SmokeTestnetTrade is Script {
    using stdJson for string;

    uint256 internal constant BUY_ETH = 0.005 ether;

    function run() external {
        ConfigReader.DeployConfig memory cfg = ConfigReader.readDeployConfig();
        require(block.chainid == cfg.chainId, "chainId mismatch");

        string memory manifest = vm.readFile(cfg.manifestPath);
        address factoryAddr = manifest.readAddress(".contracts.PumpFactoryV1");
        require(factoryAddr != address(0), "PumpFactoryV1 not in manifest");

        uint256 signerKey = vm.envUint("PRIVATE_KEY");
        address signer = vm.addr(signerKey);
        uint256 deadline = block.timestamp + 1 hours;
        bytes32 salt = keccak256(abi.encodePacked("live-trade", block.timestamp, signer));

        PumpFactoryV1 factory = PumpFactoryV1(factoryAddr);

        vm.startBroadcast(signerKey);

        (address token, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE + BUY_ETH}(
            "SlideLive", "LIVE", "ipfs://slidefun-live-trade", salt, 0, deadline
        );

        uint256 tokensHeld = MemeTokenV1(token).balanceOf(signer);
        require(tokensHeld > 0, "no tokens from initial buy");

        uint256 sellAmount = tokensHeld / 2;
        MemeTokenV1(token).approve(curve, sellAmount);
        uint256 ethOut = BondingCurveV1(payable(curve)).sell(sellAmount, 0, deadline);

        vm.stopBroadcast();

        BondingCurveV1.CurveState memory state = BondingCurveV1(payable(curve)).getState();
        require(uint256(state.status) == uint256(BondingCurveV1.CurveStatus.Trading), "unexpected status");
        require(ethOut > 0, "no eth from sell");

        console2.log("signer", signer);
        console2.log("factory", factoryAddr);
        console2.log("token", token);
        console2.log("curve", curve);
        console2.log("tokensHeldAfterCreate", tokensHeld);
        console2.log("sellAmount", sellAmount);
        console2.log("ethOut", ethOut);
        console2.log("realEthReserve", state.realEthReserve);
    }
}
