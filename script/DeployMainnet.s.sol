// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {DeployProtocol} from "./DeployProtocol.s.sol";

/// @dev Uses CONFIGURE_PATH or default config/configure.json. For mainnet template see configure.mainnet.example.json.
contract DeployMainnet is DeployProtocol {}
