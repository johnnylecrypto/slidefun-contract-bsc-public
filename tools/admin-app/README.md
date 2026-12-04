# SlideFun Admin (Vite + wagmi)

Admin dashboard cho protocol SlideFun trên Robinhood Chain.

## Stack

- **Vite + React + TypeScript**
- **wagmi v2 + viem** — `injected({ target: "metaMask" })`
- **@tanstack/react-query**

## Dev

```bash
cd tools/admin-app
npm install
npm run dev
```

Mở http://localhost:5173

ABI và deployments import trực tiếp từ repo root (`../../abi`, `../../deployments`).

## Build

```bash
npm run build
# output: dist/
```

## Deploy Vercel

Từ repo root — `vercel.json` đã cấu hình build `tools/admin-app`.

```bash
npx vercel --prod
```

## Connect ví

1. Chọn **Robinhood Testnet (46630)** hoặc Mainnet
2. Bấm **Kết nối ví** → approve MetaMask
3. Approve chuyển network nếu được hỏi

Nếu có extension ví trùng (evmAsk), app target MetaMask cụ thể qua wagmi `injected({ target: "metaMask" })`.

## Roles

| Role | Quyền |
|------|-------|
| Admin | Fee recipient, claim, grant/revoke roles |
| Dev | Fees, graduation threshold, unpause |
| Pauser | Pause |

Read on-chain luôn qua **publicClient** (không bind signer cho `eth_call`).
