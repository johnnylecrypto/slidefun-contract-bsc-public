import { keccak256, toBytes } from "viem";

export const ROLE_HASH = {
  DEFAULT_ADMIN: "0x0000000000000000000000000000000000000000000000000000000000000000" as const,
  DEV: keccak256(toBytes("DEV_ROLE")),
  PAUSER: keccak256(toBytes("PAUSER_ROLE")),
};
