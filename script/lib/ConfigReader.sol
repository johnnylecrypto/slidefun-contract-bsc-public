// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {stdJson} from "forge-std/StdJson.sol";
import {Vm} from "forge-std/Vm.sol";

/// @title ConfigReader
/// @notice Reads deploy/update JSON configs from config/configure.json and config/configure-update.json.
library ConfigReader {
    using stdJson for string;

    Vm private constant VM = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    struct DeployConfig {
        uint256 chainId;
        string network;
        address owner;
        address dev;
        address protocolFeeRecipient;
        address v3Factory;
        address positionManager;
        address weth;
        address swapRouter;
        uint24 poolFee;
        uint256 creationFeeWei;
        uint256 tradeFeeBps;
        uint256 graduationEthThresholdWei;
        bool startPaused;
        bool canonicalUniswap;
        bool writeManifest;
        string manifestPath;
    }

    struct UpdateConfig {
        uint256 chainId;
        string network;
        string signerRole;
        address protocolController;
        bool pause;
        bool unpause;
        bool setCreationFee;
        uint256 creationFeeWei;
        bool setTradeFeeBps;
        uint256 tradeFeeBps;
        bool setGraduationEthThreshold;
        uint256 graduationEthThresholdWei;
        bool setProtocolFeeRecipient;
        address protocolFeeRecipient;
        bool grantDevRole;
        address grantDevAddress;
        bool revokeDevRole;
        address revokeDevAddress;
        bool grantPauserRole;
        address grantPauserAddress;
        bool revokePauserRole;
        address revokePauserAddress;
    }

    function deployConfigPath() internal view returns (string memory) {
        return VM.envOr("CONFIGURE_PATH", string("config/configure.json"));
    }

    function updateConfigPath() internal view returns (string memory) {
        return VM.envOr("CONFIGURE_UPDATE_PATH", string("config/configure-update.json"));
    }

    function readDeployConfig() internal view returns (DeployConfig memory cfg) {
        return readDeployConfig(deployConfigPath());
    }

    function readDeployConfig(string memory path) internal view returns (DeployConfig memory cfg) {
        string memory json = VM.readFile(path);

        cfg.chainId = json.readUint(".chainId");
        cfg.network = json.readString(".network");
        cfg.owner = json.readAddress(".wallets.owner");
        cfg.dev = json.readAddress(".wallets.dev");
        cfg.protocolFeeRecipient = json.readAddress(".wallets.protocolFeeRecipient");
        cfg.v3Factory = json.readAddress(".uniswap.v3Factory");
        cfg.positionManager = json.readAddress(".uniswap.positionManager");
        cfg.weth = json.readAddress(".uniswap.weth");
        cfg.swapRouter = json.readAddress(".uniswap.swapRouter");
        cfg.poolFee = uint24(json.readUint(".uniswap.poolFee"));
        cfg.creationFeeWei = json.readUint(".protocol.creationFeeWei");
        cfg.tradeFeeBps = json.readUint(".protocol.tradeFeeBps");
        cfg.graduationEthThresholdWei = json.readUint(".protocol.graduationEthThresholdWei");
        cfg.startPaused = json.readBool(".protocol.startPaused");
        cfg.canonicalUniswap = json.readBool(".deploy.canonicalUniswap");
        cfg.writeManifest = json.readBool(".deploy.writeManifest");
        cfg.manifestPath = json.readString(".deploy.manifestPath");
    }

    function readUpdateConfig() internal view returns (UpdateConfig memory cfg) {
        return readUpdateConfig(updateConfigPath());
    }

    function readUpdateConfig(string memory path) internal view returns (UpdateConfig memory cfg) {
        string memory json = VM.readFile(path);

        cfg.chainId = json.readUint(".chainId");
        cfg.network = json.readString(".network");
        cfg.signerRole = json.readString(".signerRole");
        cfg.protocolController = json.readAddress(".contracts.protocolController");

        cfg.pause = json.readBool(".controller.pause.enabled");
        cfg.unpause = json.readBool(".controller.unpause.enabled");

        cfg.setCreationFee = json.readBool(".controller.setCreationFee.enabled");
        if (cfg.setCreationFee) cfg.creationFeeWei = json.readUint(".controller.setCreationFee.valueWei");

        cfg.setTradeFeeBps = json.readBool(".controller.setTradeFeeBps.enabled");
        if (cfg.setTradeFeeBps) cfg.tradeFeeBps = json.readUint(".controller.setTradeFeeBps.value");

        cfg.setGraduationEthThreshold = json.readBool(".controller.setGraduationEthThreshold.enabled");
        if (cfg.setGraduationEthThreshold) {
            cfg.graduationEthThresholdWei = json.readUint(".controller.setGraduationEthThreshold.valueWei");
        }

        cfg.setProtocolFeeRecipient = json.readBool(".controller.setProtocolFeeRecipient.enabled");
        if (cfg.setProtocolFeeRecipient) {
            cfg.protocolFeeRecipient = json.readAddress(".controller.setProtocolFeeRecipient.address");
        }

        cfg.grantDevRole = json.readBool(".roles.grantDevRole.enabled");
        if (cfg.grantDevRole) cfg.grantDevAddress = json.readAddress(".roles.grantDevRole.address");

        cfg.revokeDevRole = json.readBool(".roles.revokeDevRole.enabled");
        if (cfg.revokeDevRole) cfg.revokeDevAddress = json.readAddress(".roles.revokeDevRole.address");

        cfg.grantPauserRole = json.readBool(".roles.grantPauserRole.enabled");
        if (cfg.grantPauserRole) cfg.grantPauserAddress = json.readAddress(".roles.grantPauserRole.address");

        cfg.revokePauserRole = json.readBool(".roles.revokePauserRole.enabled");
        if (cfg.revokePauserRole) cfg.revokePauserAddress = json.readAddress(".roles.revokePauserRole.address");
    }

    function resolveDev(address owner, address dev) internal pure returns (address) {
        return dev == address(0) ? owner : dev;
    }

    function resolveFeeRecipient(address owner, address recipient) internal pure returns (address) {
        return recipient == address(0) ? owner : recipient;
    }
}
