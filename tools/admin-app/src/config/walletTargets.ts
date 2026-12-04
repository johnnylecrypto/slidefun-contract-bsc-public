type EthereumWindow = Window & {
  ethereum?: unknown;
  phantom?: { ethereum?: unknown };
};

export function requestWalletDiscovery() {
  if (typeof window === "undefined") return;
  window.dispatchEvent(new Event("eip6963:requestProvider"));
}

export function getInjectionStatus() {
  if (typeof window === "undefined") {
    return { hasEthereum: false, hasPhantomEthereum: false, isIframe: false, href: "" };
  }
  const win = window as EthereumWindow;
  return {
    hasEthereum: Boolean(win.ethereum),
    hasPhantomEthereum: Boolean(win.phantom?.ethereum),
    isIframe: window !== window.top,
    href: window.location.href,
  };
}

/** Prefer HTTPS / non-localhost — some wallets (Edge + Rabby) skip inject on localhost. */
export function isLocalhostUrl(href = typeof window !== "undefined" ? window.location.href : "") {
  try {
    const { hostname } = new URL(href);
    return hostname === "localhost" || hostname === "127.0.0.1";
  } catch {
    return false;
  }
}
