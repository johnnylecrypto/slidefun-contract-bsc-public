// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {stdJson} from "forge-std/StdJson.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";

import {PumpFactoryV1} from "../src/PumpFactoryV1.sol";
import {BondingCurveV1} from "../src/BondingCurveV1.sol";
import {EconomicsConstants} from "../src/libraries/EconomicsConstants.sol";
import {ConfigReader} from "./lib/ConfigReader.sol";

interface IUniswapV3Pool {
    function liquidity() external view returns (uint128);
}

/// @notice Live E2E on Robinhood testnet: createToken -> buy to graduate -> migrate to Uniswap v3.
contract SmokeTestnetE2E is Script {
    using stdJson for string;

    function run() external {
        ConfigReader.DeployConfig memory cfg = ConfigReader.readDeployConfig();
        require(block.chainid == cfg.chainId, "chainId mismatch");

        string memory manifest = vm.readFile(cfg.manifestPath);
        address factoryAddr = manifest.readAddress(".contracts.PumpFactoryV1");
        address positionManager = manifest.readAddress(".uniswap.positionManager");
        address locker = manifest.readAddress(".contracts.PermanentLiquidityLocker");
        require(factoryAddr != address(0), "PumpFactoryV1 not in manifest");

        PumpFactoryV1 factory = PumpFactoryV1(factoryAddr);
        uint256 signerKey = vm.envUint("PRIVATE_KEY");
        address signer = vm.addr(signerKey);

        bytes32 salt = keccak256(abi.encodePacked("smoke", block.timestamp, signer));
        uint256 deadline = block.timestamp + 1 hours;

        vm.startBroadcast(signerKey);

        (address token, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "SlideSmoke", "SMOKE", "ipfs://slidefun-smoke-test", salt, 0, deadline
        );

        require(BondingCurveV1(payable(curve)).pool() == address(0), "pool must be deferred to migrate");

        uint256 maxEth = BondingCurveV1(payable(curve)).maxBuyInput();
        BondingCurveV1(payable(curve)).buy{value: maxEth}(0, deadline);

        BondingCurveV1.CurveState memory preMigrate = BondingCurveV1(payable(curve)).getState();
        require(
            uint256(preMigrate.status) == uint256(BondingCurveV1.CurveStatus.GraduationPending),
            "not graduation pending"
        );

        (address migratedPool, uint256 positionId) = BondingCurveV1(payable(curve)).migrate();

        vm.stopBroadcast();

        address pool = migratedPool;
        require(BondingCurveV1(payable(curve)).pool() == pool, "pool mismatch");
        require(positionId > 0, "no position");
        require(IERC721(positionManager).ownerOf(positionId) == locker, "lp not locked");
        require(IUniswapV3Pool(pool).liquidity() > 0, "zero pool liquidity");

        BondingCurveV1.CurveState memory postMigrate = BondingCurveV1(payable(curve)).getState();
        require(uint256(postMigrate.status) == uint256(BondingCurveV1.CurveStatus.Migrated), "not migrated");

        console2.log("signer", signer);
        console2.log("factory", factoryAddr);
        console2.log("token", token);
        console2.log("curve", curve);
        console2.log("pool", pool);
        console2.log("positionId", positionId);
        console2.log("maxBuyEth", maxEth);
        console2.log("locker", locker);
    }
}
