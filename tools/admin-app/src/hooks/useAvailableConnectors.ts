import { useCallback, useEffect, useState } from "react";
import type { Connector } from "wagmi";
import { useConnectors } from "wagmi";
import {
  getInjectionStatus,
  isLocalhostUrl,
  requestWalletDiscovery,
} from "../config/walletTargets";

export type WalletDiag = {
  hasEthereum: boolean;
  hasPhantomEthereum: boolean;
  isIframe: boolean;
  href: string;
  isLocalhost: boolean;
};

function readDiag(): WalletDiag {
  const status = getInjectionStatus();
  return {
    ...status,
    isLocalhost: isLocalhostUrl(status.href),
  };
}

function emptyHint(diag: WalletDiag) {
  if (diag.isIframe) {
    return "Trang đang chạy trong iframe/embedded browser — mở bằng Chrome/Edge/Brave thật.";
  }
  if (diag.isLocalhost && !diag.hasEthereum && !diag.hasPhantomEthereum) {
    return [
      "Một số ví (Rabby trên Edge) không inject trên localhost.",
      "Dùng bản deploy HTTPS, hoặc ngrok, rồi thử lại.",
      "Hoặc mở Chrome và đảm bảo Rabby Site access = On all sites.",
    ].join("\n");
  }
  if (!diag.hasEthereum && !diag.hasPhantomEthereum) {
    return [
      "Không thấy extension ví trên tab này.",
      "Unlock Rabby/Phantom, Site access = On all sites, rồi Quét lại.",
    ].join("\n");
  }
  return "Không nhận diện được ví. Unlock extension rồi Quét lại.";
}

/** Normalize MetaMask / Rabby Wallet / Phantom into one family key. */
function walletFamily(connector: Connector) {
  const id = connector.id.toLowerCase();
  const name = connector.name.trim().toLowerCase();
  const text = `${id} ${name}`;

  if (text.includes("rabby") || id === "io.rabby") return "rabby";
  if (text.includes("phantom") || id === "app.phantom") return "phantom";
  if (text.includes("metamask") || id === "io.metamask") return "metamask";
  if (text.includes("coinbase")) return "coinbase";
  if (id === "injected" || name === "injected" || name === "browser wallet") return "injected";
  return id || name;
}

function preferConnector(a: Connector, b: Connector) {
  // Prefer EIP-6963 entries (usually have icon + rdns-like id)
  const score = (connector: Connector) => {
    let value = 0;
    if (connector.icon) value += 2;
    if (connector.id.includes(".")) value += 1; // rdns style id
    if (connector.id !== "injected") value += 1;
    return value;
  };
  return score(a) >= score(b) ? a : b;
}

async function resolveAvailable(connectors: readonly Connector[]) {
  requestWalletDiscovery();

  const withProvider: Connector[] = [];
  for (const connector of connectors) {
    try {
      const provider = await connector.getProvider();
      if (provider) withProvider.push(connector);
    } catch {
      // skip
    }
  }

  const byFamily = new Map<string, Connector>();
  for (const connector of withProvider) {
    const family = walletFamily(connector);
    const existing = byFamily.get(family);
    byFamily.set(family, existing ? preferConnector(existing, connector) : connector);
  }

  // If any named wallet exists, hide generic Injected
  const named = [...byFamily.entries()].filter(([family]) => family !== "injected");
  const list = named.length > 0 ? named.map(([, connector]) => connector) : [...byFamily.values()];

  return list.sort((a, b) => a.name.localeCompare(b.name));
}

export function useAvailableConnectors(active: boolean) {
  const connectors = useConnectors();
  const [available, setAvailable] = useState<Connector[]>([]);
  const [scanning, setScanning] = useState(false);
  const [hint, setHint] = useState<string>();
  const [diag, setDiag] = useState<WalletDiag>();
  const [scanTick, setScanTick] = useState(0);

  const rescan = useCallback(() => {
    setScanTick((value) => value + 1);
  }, []);

  useEffect(() => {
    if (!active) return;

    let cancelled = false;

    async function scan() {
      setScanning(true);
      const next = await resolveAvailable(connectors);
      if (cancelled) return;

      const nextDiag = readDiag();
      setDiag(nextDiag);
      setAvailable(next);
      setScanning(false);
      setHint(next.length === 0 ? emptyHint(nextDiag) : undefined);
    }

    scan();
    const t1 = window.setTimeout(scan, 400);
    const t2 = window.setTimeout(scan, 1200);

    return () => {
      cancelled = true;
      window.clearTimeout(t1);
      window.clearTimeout(t2);
    };
  }, [active, connectors, scanTick]);

  return { connectors: available, scanning, hint, diag, rescan };
}
