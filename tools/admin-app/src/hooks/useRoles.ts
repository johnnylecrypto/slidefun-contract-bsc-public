import { useAccount, useReadContracts } from "wagmi";
import { abis } from "../abis";
import { ROLE_HASH } from "../lib/roles";
import type { RoleFlags } from "../types";
import { asAddr, useManifest } from "./useManifest";

const EMPTY_ROLES: RoleFlags = {
  admin: false,
  dev: false,
  pauser: false,
  lockerAdmin: false,
};

export function useRoles(): RoleFlags {
  const { address, isConnected } = useAccount();
  const manifest = useManifest();
  const controller = manifest.contracts.ProtocolController;
  const locker = manifest.contracts.PermanentLiquidityLocker;

  const { data } = useReadContracts({
    contracts: address
      ? [
          {
            address: asAddr(controller),
            abi: abis.protocolController,
            functionName: "hasRole",
            args: [ROLE_HASH.DEFAULT_ADMIN, address],
          },
          {
            address: asAddr(controller),
            abi: abis.protocolController,
            functionName: "hasRole",
            args: [ROLE_HASH.DEV, address],
          },
          {
            address: asAddr(controller),
            abi: abis.protocolController,
            functionName: "hasRole",
            args: [ROLE_HASH.PAUSER, address],
          },
          {
            address: asAddr(locker),
            abi: abis.permanentLiquidityLocker,
            functionName: "hasRole",
            args: [ROLE_HASH.DEFAULT_ADMIN, address],
          },
        ]
      : [],
    query: { enabled: isConnected && Boolean(address && controller) },
  });

  if (!data) return EMPTY_ROLES;

  return {
    admin: Boolean(data[0]?.result),
    dev: Boolean(data[1]?.result),
    pauser: Boolean(data[2]?.result),
    lockerAdmin: Boolean(data[3]?.result),
  };
}
