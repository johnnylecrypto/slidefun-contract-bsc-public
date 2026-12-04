import bondingCurve from "@abi/BondingCurveV1.json";
import memeToken from "@abi/MemeTokenV1.json";
import permanentLiquidityLocker from "@abi/PermanentLiquidityLocker.json";
import protocolController from "@abi/ProtocolController.json";
import pumpFactory from "@abi/PumpFactoryV1.json";
import uniswapMigrator from "@abi/UniswapV3Migrator.json";

export const abis = {
  protocolController: protocolController.abi,
  pumpFactory: pumpFactory.abi,
  bondingCurve: bondingCurve.abi,
  memeToken: memeToken.abi,
  uniswapMigrator: uniswapMigrator.abi,
  permanentLiquidityLocker: permanentLiquidityLocker.abi,
} as const;
