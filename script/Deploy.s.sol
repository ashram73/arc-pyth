// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/PriceReader.sol";

/**
 * Deploy PriceReader to Arc Testnet.
 *
 * Usage:
 *   forge script script/Deploy.s.sol \
 *     --rpc-url https://rpc.testnet.arc.network \
 *     --private-key $PRIVATE_KEY \
 *     --broadcast --legacy --skip-simulation
 *
 * NOTE the --skip-simulation flag: Arc's RPC doesn't support the simulation
 * step Foundry runs by default, so deploys fail without it. (Gotcha #1.)
 */
contract Deploy is Script {
    // Pyth on Arc Testnet. If you're on another chain, look yours up at:
    // https://docs.pyth.network/price-feeds/contract-addresses/evm
    address constant PYTH_ARC_TESTNET =
        0x2880aB155794e7179c9eE2e38200202908C17B43;

    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(pk);

        PriceReader reader = new PriceReader(PYTH_ARC_TESTNET);
        console.log("PriceReader deployed at:", address(reader));

        vm.stopBroadcast();
    }
}
