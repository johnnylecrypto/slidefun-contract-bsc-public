// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {AgentGate} from "../src/agent/AgentGate.sol";
import {MockAgentID} from "../test/mocks/MockAgentID.sol";

/// @dev Testnet (97): AGENT_ID unset -> deploys MockAgentID and mints MOCK_NAMES (comma-free: MOCK_NAME_1..3 optional).
///      Mainnet (56): AGENT_ID must be set to the real Agent ID registry; the mock is never deployed.
///      Usage: PRIVATE_KEY=... forge script script/DeployAgentGate.s.sol --rpc-url bsc_testnet --broadcast
contract DeployAgentGate is Script {
    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        address agentId = vm.envOr("AGENT_ID", address(0));

        vm.startBroadcast(deployerKey);
        if (agentId == address(0)) {
            require(block.chainid != 56, "mainnet needs AGENT_ID");
            MockAgentID mock = new MockAgentID(deployer);
            agentId = address(mock);
            mock.mint(deployer, "slidefun-test");
            console2.log("MockAgentID", agentId);
        }
        AgentGate gate = new AgentGate(agentId);
        vm.stopBroadcast();

        console2.log("chainId", block.chainid);
        console2.log("AgentID", agentId);
        console2.log("AgentGate", address(gate));
    }
}
