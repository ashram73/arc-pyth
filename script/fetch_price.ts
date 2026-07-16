/**
 * fetch_price.ts — the off-chain half of Pyth's pull model.
 *
 * This script:
 *   1. fetches a signed price update from Hermes (Pyth's off-chain service)
 *   2. reads the live price out of it (for display)
 *   3. sends the update to your PriceReader contract on Arc, which writes the
 *      fresh price on-chain and reads it back
 *
 * Run:
 *   npm install viem
 *   PRIVATE_KEY=0x... READER=0x... npx tsx script/fetch_price.ts
 */

import {
  createWalletClient,
  createPublicClient,
  http,
  parseAbi,
} from "viem";
import { privateKeyToAccount } from "viem/accounts";

// ---- config ---------------------------------------------------------------

const RPC = "https://rpc.testnet.arc.network";
const HERMES = "https://hermes.pyth.network";

// BTC/USD. Feed IDs are the SAME on every chain. Full list:
// https://www.pyth.network/developers/price-feed-ids
const BTC_USD =
  "0xe62df6c8b4a85fe1a67db44dc12de5db330f7ac66b72dc658afedf0f4a415b43";

const READER = process.env.READER as `0x${string}`;
const PRIVATE_KEY = process.env.PRIVATE_KEY as `0x${string}`;

// Arc Testnet chain definition (viem may already ship this as `arcTestnet`).
const arcTestnet = {
  id: 5042002,
  name: "Arc Testnet",
  nativeCurrency: { name: "USDC", symbol: "USDC", decimals: 18 },
  rpcUrls: { default: { http: [RPC] } },
} as const;

const READER_ABI = parseAbi([
  "function updateAndRead(bytes[] updateData, bytes32 feedId) payable returns (int64 price, int32 expo)",
]);

// ---- 1) fetch a signed update from Hermes ---------------------------------

async function getHermesUpdate(feedId: string) {
  const url = `${HERMES}/v2/updates/price/latest?ids[]=${feedId}`;
  const res = await fetch(url);
  if (!res.ok) throw new Error(`Hermes ${res.status}`);
  const data = await res.json();

  // human-readable price, for display
  const p = data.parsed[0].price;
  const human = Number(p.price) * Math.pow(10, p.expo);

  // the binary blobs the contract needs (hex, 0x-prefixed)
  const updateData: `0x${string}`[] = data.binary.data.map(
    (h: string) => ("0x" + h) as `0x${string}`
  );

  return { human, updateData };
}

// ---- 2 + 3) send it on-chain and read it back -----------------------------

async function main() {
  const { human, updateData } = await getHermesUpdate(BTC_USD);
  console.log(`Live BTC/USD from Hermes: $${human.toLocaleString()}`);

  if (!READER || !PRIVATE_KEY) {
    console.log("\nSet READER and PRIVATE_KEY to push it on-chain.");
    return;
  }

  const account = privateKeyToAccount(PRIVATE_KEY);
  const publicClient = createPublicClient({
    chain: arcTestnet as any,
    transport: http(RPC),
  });
  const wallet = createWalletClient({
    account,
    chain: arcTestnet as any,
    transport: http(RPC),
  });

  // Query the Pyth fee via the contract's own IPyth reference by simulating.
  // Simplest: send a little native token; the contract refunds the excess.
  const fee = 1_000_000_000_000_000n; // 0.001, plenty; excess is refunded

  const hash = await wallet.writeContract({
    chain: arcTestnet as any,
    address: READER,
    abi: READER_ABI,
    functionName: "updateAndRead",
    args: [updateData, BTC_USD as `0x${string}`],
    value: fee,
  });

  console.log(`Update tx sent: ${hash}`);
  const receipt = await publicClient.waitForTransactionReceipt({ hash });
  console.log(`Confirmed in block ${receipt.blockNumber}. Price is now on-chain.`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
