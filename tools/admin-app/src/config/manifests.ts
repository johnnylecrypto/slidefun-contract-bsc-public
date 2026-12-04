import manifest56 from "@deployments/56.json";
import manifest4663 from "@deployments/4663.json";
import manifest46630 from "@deployments/46630.json";
import type { DeploymentManifest } from "../types";

const BY_CHAIN: Record<number, DeploymentManifest> = {
  56: manifest56 as DeploymentManifest,
  46630: manifest46630 as DeploymentManifest,
  4663: manifest4663 as DeploymentManifest,
};

export function getManifest(chainId: number): DeploymentManifest {
  return BY_CHAIN[chainId] ?? manifest46630;
}

export function manifestHasContracts(manifest: DeploymentManifest): boolean {
  return Boolean(manifest.contracts?.ProtocolController && manifest.contracts?.PumpFactoryV1);
}
