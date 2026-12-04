import { useChainId } from "wagmi";
import { getManifest } from "../config/manifests";
import type { DeploymentManifest } from "../types";

export function useManifest(): DeploymentManifest {
  const chainId = useChainId();
  return getManifest(chainId);
}

export function asAddr(address: string): `0x${string}` {
  return address as `0x${string}`;
}
