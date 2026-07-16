# Using Pyth Price Feeds on Arc

A small, complete, **working** example of reading [Pyth](https://pyth.network) price feeds inside a smart contract on [Arc](https://arc.network)  Circle's stablecoin Layer 1.

Most Pyth tutorials target Ethereum or Base. Arc is newer, a few details differ, and a couple of things tripped me up when I built a live prediction market on it. This repo is the guide I wish I'd had: the addresses, the exact flow, and the gotchas.

> Built from a real, deployed app  a prediction market on Arc that settles daily crypto markets trustlessly using these exact feeds.

---

## What you'll learn

- How Pyth's **pull oracle** model actually works (it confuses almost everyone at first)
- The Pyth contract address and price-feed IDs for **Arc Testnet**
- How to read a price on-chain, end to end
- The **gotchas** specific to Arc that aren't in the official docs

---

## The one thing to understand: Pyth is a *pull* oracle

This is the part that trips people up. With most oracles you just call "get price" and you're done. Pyth is different — prices are **not sitting on-chain waiting for you**. You bring them.

The flow has an off-chain step and an on-chain step:

```
   OFF-CHAIN                          ON-CHAIN
 ┌───────────┐   updateData    ┌──────────────────────┐
 │  Hermes   │ ──────────────► │  updatePriceFeeds()   │
 │  (Pyth's  │  (signed blob)  │  writes fresh price   │
 │  service) │                 └──────────┬───────────┘
 └───────────┘                            │
                                          ▼
                              ┌──────────────────────┐
                              │ getPriceNoOlderThan() │
                              │   read & use price    │
                              └──────────────────────┘
```

1. Your backend fetches a **signed price update** from Hermes (off-chain, free).
2. You pass that blob into your transaction; the contract calls `updatePriceFeeds()` (paying a tiny fee) to write the price on-chain.
3. You read it back with `getPriceNoOlderThan()` and use it.

The update is cryptographically signed by Pyth, so even though *you* submit it, **you can't forge the price**. That's what makes it trustless.

---

## Addresses & feed IDs (Arc Testnet)

| Thing | Value |
|---|---|
| Pyth contract (Arc Testnet) | `0x2880aB155794e7179c9eE2e38200202908C17B43` |
| Hermes endpoint | `https://hermes.pyth.network` |
| Arc Testnet RPC | `https://rpc.testnet.arc.network` |
| Arc Testnet chain ID | `5042002` |

Price feed IDs (these are the **same on every chain**):

| Pair | Feed ID |
|---|---|
| BTC/USD | `0xe62df6c8b4a85fe1a67db44dc12de5db330f7ac66b72dc658afedf0f4a415b43` |
| ETH/USD | `0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace` |
| SOL/USD | `0xef0d8b6fda2ceba41da15d4095d1da392a0d2f8ed0c6c7bc0f4cfac8c280b56d` |

Full feed list: https://www.pyth.network/developers/price-feed-ids

---

## Quick start

### 1. Deploy the contract

```bash
forge install foundry-rs/forge-std

forge script script/Deploy.s.sol \
  --rpc-url https://rpc.testnet.arc.network \
  --private-key $PRIVATE_KEY \
  --broadcast --legacy --skip-simulation
```

Copy the printed `PriceReader deployed at: 0x...` address.

### 2. Push a live price on-chain and read it

```bash
npm install viem
READER=0xYourContract PRIVATE_KEY=0xYourKey npx tsx script/fetch_price.ts
```

You'll see the live BTC price from Hermes, then a transaction that writes it on-chain.

---

## The contract, explained

[`src/PriceReader.sol`](src/PriceReader.sol) shows three things:

- **`readPrice(feedId)`** — read whatever price is currently on-chain (cheap, view). Reverts if nobody's updated it recently.
- **`updateAndRead(updateData, feedId)`** — the real flow: push a fresh Hermes update, pay the fee, read it back. Excess fee is refunded.
- **`isAbove(updateData, feedId, target)`** — a practical example. Is the asset above a target price? This is the exact primitive behind a "Will BTC close above $X?" prediction market.

Every function is commented line by line.

---

## Gotchas (the stuff that cost me hours)

These aren't in the standard docs, or are easy to miss:

**1. `--skip-simulation` is required on Arc.**
Foundry simulates transactions before broadcasting. Arc's RPC doesn't support that step the way Foundry expects, so deploys fail without `--skip-simulation`. Add it to every `forge script` broadcast.

**2. Targets must share Pyth's exponent.**
Pyth returns a price and an `expo` (exponent). USD pairs use `expo = -8`, so a price of `$65,000` comes back as `price = 6_500_000_000_000` with `expo = -8`. If you compare against a target, scale your target the same way (multiply by `1e8`). Comparing raw dollars to Pyth's integer will always be wrong.

**3. The price you *display* and the price you *settle on* come from different places — and that's fine.**
For a live UI, fetch prices straight from Hermes over HTTP (free, no gas, updates every second). For anything that must be trustless (settlement, payouts), read from the **contract** after an on-chain update. Both come from Pyth, so they match; you just use the cheap path for display and the on-chain path for truth.

**4. Always send a little extra for the fee — it's refunded.**
`getUpdateFee()` gives the exact fee, but it can vary slightly. The pattern in this repo sends a small fixed amount and refunds the excess, so you never fail on a fee-too-low revert.

**5. Arc wasn't part of Pyth's July 2026 EVM upgrade.**
Pyth upgraded its core EVM contracts on 2026-07-31 and some chains got new addresses. Arc was **not** on that list, so the address above stays valid. If Arc later joins an upgrade, re-check the [official address page](https://docs.pyth.network/price-feeds/contract-addresses/evm).

**6. Hermes will require an API key after 2026-07-31.**
Pyth announced authentication for Hermes. For now the public endpoint works; longer-term, get a key from Pyth so your backend keeps working.

---

## See it live

This repo is the distilled core of a real app: a prediction market on Arc where three crypto price markets open every day and settle **trustlessly** using these feeds — no admin decides the outcome, the contract reads Pyth directly.

*(Add your app / demo link here.)*

---

## Resources

- Pyth docs: https://docs.pyth.network
- Pyth EVM addresses: https://docs.pyth.network/price-feeds/contract-addresses/evm
- Feed IDs: https://www.pyth.network/developers/price-feed-ids
- Arc docs: https://docs.arc.network
- Hermes API: https://hermes.pyth.network/docs


