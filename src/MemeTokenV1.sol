// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ProtocolErrors} from "./errors/ProtocolErrors.sol";

/// @title MemeTokenV1
/// @notice Fixed-supply ERC-20 meme token minted once to its bonding curve.
contract MemeTokenV1 is ERC20 {
    string private _metadataURI;
    address public immutable bondingCurve;

    constructor(string memory name_, string memory symbol_, string memory metadataURI_, address bondingCurve_)
        ERC20(name_, symbol_)
    {
        if (bondingCurve_ == address(0)) revert ProtocolErrors.InvalidAddress();
        _metadataURI = metadataURI_;
        bondingCurve = bondingCurve_;
        _mint(bondingCurve_, 1_000_000_000 ether);
    }

    function metadataURI() external view returns (string memory) {
        return _metadataURI;
    }

    function burn(uint256 amount) external {
        _burn(msg.sender, amount);
    }
}
