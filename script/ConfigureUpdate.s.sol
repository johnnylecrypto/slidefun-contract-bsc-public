// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

import {ProtocolController} from "../src/ProtocolController.sol";
import {ConfigReader} from "./lib/ConfigReader.sol";

/// @title ConfigureUpdate
/// @notice Apply post-deploy changes from config/configure-update.json (copy from configure-update.example.json).
contract ConfigureUpdate is Script {
    function run() external {
        ConfigReader.UpdateConfig memory cfg = ConfigReader.readUpdateConfig();
        require(block.chainid == cfg.chainId, "chainId mismatch");

        uint256 signerKey = vm.envUint("PRIVATE_KEY");
        address signer = vm.addr(signerKey);

        console2.log("network", cfg.network);
        console2.log("signer", signer);
        console2.log("signerRole", cfg.signerRole);

        vm.startBroadcast(signerKey);
        _applyControllerUpdates(cfg);
        _applyRoleUpdates(cfg);
        vm.stopBroadcast();
    }

    function _applyControllerUpdates(ConfigReader.UpdateConfig memory cfg) internal {
        ProtocolController controller = ProtocolController(cfg.protocolController);

        if (cfg.pause) {
            console2.log("action", "pause");
            controller.pause();
        }
        if (cfg.unpause) {
            console2.log("action", "unpause");
            controller.unpause();
        }
        if (cfg.setCreationFee) {
            console2.log("action", "setCreationFee");
            controller.setCreationFee(cfg.creationFeeWei);
        }
        if (cfg.setTradeFeeBps) {
            console2.log("action", "setTradeFeeBps");
            controller.setTradeFeeBps(cfg.tradeFeeBps);
        }
        if (cfg.setGraduationEthThreshold) {
            console2.log("action", "setGraduationEthThreshold");
            controller.setGraduationEthThreshold(cfg.graduationEthThresholdWei);
        }
        if (cfg.setProtocolFeeRecipient) {
            console2.log("action", "setProtocolFeeRecipient");
            controller.setProtocolFeeRecipient(cfg.protocolFeeRecipient);
        }
    }

    function _applyRoleUpdates(ConfigReader.UpdateConfig memory cfg) internal {
        AccessControl controller = AccessControl(cfg.protocolController);
        bytes32 devRole = keccak256("DEV_ROLE");
        bytes32 pauserRole = keccak256("PAUSER_ROLE");

        if (cfg.grantDevRole) {
            console2.log("action", "grantDevRole");
            controller.grantRole(devRole, cfg.grantDevAddress);
        }
        if (cfg.revokeDevRole) {
            console2.log("action", "revokeDevRole");
            controller.revokeRole(devRole, cfg.revokeDevAddress);
        }
        if (cfg.grantPauserRole) {
            console2.log("action", "grantPauserRole");
            controller.grantRole(pauserRole, cfg.grantPauserAddress);
        }
        if (cfg.revokePauserRole) {
            console2.log("action", "revokePauserRole");
            controller.revokeRole(pauserRole, cfg.revokePauserAddress);
        }
    }
}
