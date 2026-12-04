/// <reference types="vite/client" />

interface ForgeArtifact {
  abi: readonly Record<string, unknown>[];
}

declare module "@abi/*.json" {
  const artifact: ForgeArtifact;
  export default artifact;
}

declare module "@deployments/*.json" {
  const manifest: DeploymentManifest;
  export default manifest;
}

interface DeploymentManifest {
  chainId: number;
  network: string;
  contracts: Record<string, string>;
  uniswap?: Record<string, string>;
  economics?: Record<string, string | number>;
}
