// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";

import {PumpFactoryV1} from "../src/PumpFactoryV1.sol";
import {ProtocolController} from "../src/ProtocolController.sol";
import {UniswapV3Migrator} from "../src/UniswapV3Migrator.sol";
import {PermanentLiquidityLocker} from "../src/PermanentLiquidityLocker.sol";
import {EconomicsConstants} from "../src/libraries/EconomicsConstants.sol";
import {ConfigReader} from "./lib/ConfigReader.sol";

/// @title DeployProtocol
/// @notice Deploy full stack from config/configure.json (copy from configure.example.json).
contract DeployProtocol is Script {
    function run() external {
        ConfigReader.DeployConfig memory cfg = ConfigReader.readDeployConfig();
        require(block.chainid == cfg.chainId, "chainId mismatch");

        address owner = cfg.owner;
        address dev = ConfigReader.resolveDev(owner, cfg.dev);
        address feeRecipient = ConfigReader.resolveFeeRecipient(owner, cfg.protocolFeeRecipient);

        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address signer = vm.addr(deployerKey);

        vm.startBroadcast(deployerKey);

        ProtocolController controller = new ProtocolController(owner, dev, feeRecipient);
        PermanentLiquidityLocker locker = new PermanentLiquidityLocker(owner, cfg.positionManager);
        UniswapV3Migrator migrator = new UniswapV3Migrator(
            cfg.positionManager, cfg.v3Factory, cfg.weth, address(locker), address(controller), address(0), cfg.poolFee
        );
        PumpFactoryV1 factory = new PumpFactoryV1(address(controller), address(migrator));

        migrator.setFactory(address(factory));

        if (signer == owner || signer == dev) {
            _applyInitialProtocol(controller, cfg);
            if (cfg.startPaused) controller.pause();
        } else if (_needsProtocolOverride(cfg) || cfg.startPaused) {
            console2.log("WARN: deployer is not owner/dev; run ConfigureUpdate for protocol overrides / pause");
        }

        vm.stopBroadcast();

        _logDeploy(cfg, controller, locker, migrator, factory, owner, dev, feeRecipient);
    }

    function _needsProtocolOverride(ConfigReader.DeployConfig memory cfg) internal pure returns (bool) {
        return cfg.creationFeeWei != EconomicsConstants.DEFAULT_CREATION_FEE
            || cfg.tradeFeeBps != EconomicsConstants.DEFAULT_TRADE_FEE_BPS
            || cfg.graduationEthThresholdWei != EconomicsConstants.DEFAULT_GRADUATION_ETH_THRESHOLD;
    }

    function _applyInitialProtocol(ProtocolController controller, ConfigReader.DeployConfig memory cfg) internal {
        if (controller.creationFee() != cfg.creationFeeWei) controller.setCreationFee(cfg.creationFeeWei);
        if (controller.tradeFeeBps() != cfg.tradeFeeBps) controller.setTradeFeeBps(cfg.tradeFeeBps);
        if (controller.graduationEthThreshold() != cfg.graduationEthThresholdWei) {
            controller.setGraduationEthThreshold(cfg.graduationEthThresholdWei);
        }
    }

    function _logDeploy(
        ConfigReader.DeployConfig memory cfg,
        ProtocolController controller,
        PermanentLiquidityLocker locker,
        UniswapV3Migrator migrator,
        PumpFactoryV1 factory,
        address owner,
        address dev,
        address feeRecipient
    ) internal view {
        console2.log("network", cfg.network);
        console2.log("chainId", block.chainid);
        console2.log("canonicalUniswap", cfg.canonicalUniswap);
        console2.log("ProtocolController", address(controller));
        console2.log("Locker", address(locker));
        console2.log("Migrator", address(migrator));
        console2.log("Factory", address(factory));
        console2.log("owner", owner);
        console2.log("dev", dev);
        console2.log("protocolFeeRecipient", feeRecipient);
        console2.log("swapRouter", cfg.swapRouter);
        if (cfg.writeManifest) console2.log("manifestPath", cfg.manifestPath);
    }
}
