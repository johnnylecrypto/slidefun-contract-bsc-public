// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {DeployProtocol} from "./DeployProtocol.s.sol";

/// @dev Uses CONFIGURE_PATH or default config/configure.json. For testnet template see configure.testnet.example.json.
contract DeployTestnet is DeployProtocol {}
