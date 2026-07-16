// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * PriceReader — a minimal, well-commented example of reading Pyth prices
 * on Arc (Circle's stablecoin L1).
 *
 * Pyth is a PULL oracle. Prices are NOT automatically on-chain. Instead:
 *
 *   1. Your backend fetches a signed price update from Hermes (off-chain).
 *   2. You send that update to the Pyth contract inside your transaction,
 *      paying a tiny fee, which writes the fresh price on-chain.
 *   3. You read the price back and use it.
 *
 * This contract shows both halves:
 *   - readPrice():     just read whatever price is currently stored
 *   - updateAndRead(): push a fresh Hermes update, then read (the real flow)
 *   - isAbove():       a practical example — is BTC above some target?
 *
 * See the README for the Arc Pyth address, feed IDs, and gotchas.
 */

/// The subset of the Pyth interface we need. The full interface lives in
/// @pythnetwork/pyth-sdk-solidity, but these four functions are enough.
interface IPyth {
    struct Price {
        int64  price;        // the price
        uint64 conf;         // a confidence interval around the price
        int32  expo;         // the exponent: real price = price * 10^expo
        uint256 publishTime; // unix timestamp of this price
    }

    /// How much native gas token you must send to apply `updateData`.
    function getUpdateFee(bytes[] calldata updateData) external view returns (uint256);

    /// Push signed price updates on-chain. Pay at least getUpdateFee().
    function updatePriceFeeds(bytes[] calldata updateData) external payable;

    /// Read a price, reverting if it's older than `age` seconds.
    function getPriceNoOlderThan(bytes32 id, uint256 age) external view returns (Price memory);
}

contract PriceReader {
    IPyth public immutable pyth;

    /// Reject prices older than this many seconds (5 minutes here).
    uint256 public constant MAX_AGE = 300;

    /// @param _pyth The Pyth contract address on your chain.
    ///        On Arc Testnet: 0x2880aB155794e7179c9eE2e38200202908C17B43
    constructor(address _pyth) {
        pyth = IPyth(_pyth);
    }

    // --------------------------------------------------------------- reading

    /**
     * Read the currently-stored price for a feed, without updating it.
     * Reverts if no fresh price is on-chain yet. Good for cheap reads when
     * you know someone updated the feed recently.
     *
     * Returns the human-readable integer price and its exponent so the caller
     * can scale it: realPrice = price * 10^expo.
     */
    function readPrice(bytes32 feedId)
        external
        view
        returns (int64 price, int32 expo, uint256 publishTime)
    {
        IPyth.Price memory p = pyth.getPriceNoOlderThan(feedId, MAX_AGE);
        return (p.price, p.expo, p.publishTime);
    }

    /**
     * The real flow: push a fresh Hermes update on-chain, then read it.
     *
     * `updateData` comes from Hermes (see script/fetch_price.ts). You must
     * send enough native token to cover the Pyth fee; any excess is refunded.
     */
    function updateAndRead(bytes[] calldata updateData, bytes32 feedId)
        external
        payable
        returns (int64 price, int32 expo)
    {
        // 1) ask Pyth what this update costs
        uint256 fee = pyth.getUpdateFee(updateData);
        require(msg.value >= fee, "insufficient pyth fee");

        // 2) write the fresh price on-chain
        pyth.updatePriceFeeds{value: fee}(updateData);

        // 3) read it back
        IPyth.Price memory p = pyth.getPriceNoOlderThan(feedId, MAX_AGE);

        // refund any overpayment so callers can be generous with msg.value
        if (msg.value > fee) {
            (bool ok, ) = msg.sender.call{value: msg.value - fee}("");
            require(ok, "refund failed");
        }

        return (p.price, p.expo);
    }

    // ------------------------------------------------------------- example use

    /**
     * A practical example: after updating the feed, is the asset trading above
     * `target`? `target` must use the SAME exponent Pyth uses for this feed
     * (e.g. 1e8 for USD pairs), so the comparison is apples-to-apples.
     *
     * This is exactly the primitive behind a "Will BTC close above $X?" market.
     */
    function isAbove(
        bytes[] calldata updateData,
        bytes32 feedId,
        int64 target
    ) external payable returns (bool above, int64 price) {
        uint256 fee = pyth.getUpdateFee(updateData);
        require(msg.value >= fee, "insufficient pyth fee");
        pyth.updatePriceFeeds{value: fee}(updateData);

        IPyth.Price memory p = pyth.getPriceNoOlderThan(feedId, MAX_AGE);

        if (msg.value > fee) {
            (bool ok, ) = msg.sender.call{value: msg.value - fee}("");
            require(ok, "refund failed");
        }

        return (p.price > target, p.price);
    }

    /// Allow the contract to receive native token (for fees/refunds).
    receive() external payable {}
}
