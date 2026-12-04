import { createConfig, http, injected } from "wagmi";
import { bscMainnet, robinhoodMainnet, robinhoodTestnet } from "./config/chains";

export const wagmiConfig = createConfig({
  chains: [bscMainnet, robinhoodTestnet, robinhoodMainnet],
  // EIP-6963 discovers Rabby / Phantom / MetaMask without duplicate static targets
  multiInjectedProviderDiscovery: true,
  connectors: [injected({ unstable_shimAsyncInject: 2000 })],
  transports: {
    [bscMainnet.id]: http("https://bsc-dataseed.bnbchain.org"),
    [robinhoodTestnet.id]: http("https://rpc.testnet.chain.robinhood.com"),
    [robinhoodMainnet.id]: http("https://rpc.mainnet.chain.robinhood.com"),
  },
});
