export interface DeploymentManifest {
  chainId: number;
  network: string;
  contracts: Record<string, string>;
  uniswap?: Record<string, string>;
  economics?: Record<string, string | number>;
}

export type TabId = "overview" | "contracts" | "economics" | "actions" | "inspector" | "activity";

export interface RoleFlags {
  admin: boolean;
  dev: boolean;
  pauser: boolean;
  lockerAdmin: boolean;
}
