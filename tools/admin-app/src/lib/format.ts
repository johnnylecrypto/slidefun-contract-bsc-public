import { formatEther, formatUnits } from "viem";

export function shortAddr(addr: string | undefined): string {
  if (!addr) return "—";
  return `${addr.slice(0, 6)}…${addr.slice(-4)}`;
}

export function formatEth(wei: bigint | undefined): string {
  if (wei === undefined) return "—";
  return `${formatEther(wei)} ETH`;
}

export function formatBps(bps: number | bigint | undefined): string {
  if (bps === undefined) return "—";
  const n = Number(bps);
  return `${n} bps (${(n / 100).toFixed(2)}%)`;
}

export function formatTokens(wei: bigint | undefined): string {
  if (wei === undefined) return "—";
  return formatUnits(wei, 18);
}

export function explorerAddress(chainId: number, address: string): string {
  const base =
    chainId === 4663
      ? "https://explorer.chain.robinhood.com"
      : "https://explorer.testnet.chain.robinhood.com";
  return `${base}/address/${address}`;
}

export function explorerTx(chainId: number, hash: string): string {
  const base =
    chainId === 4663
      ? "https://explorer.chain.robinhood.com"
      : "https://explorer.testnet.chain.robinhood.com";
  return `${base}/tx/${hash}`;
}
