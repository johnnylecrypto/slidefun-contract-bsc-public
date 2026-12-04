// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @notice TESTNET ONLY. Stand-in for the Agent ID registry (not deployed on BSC testnet).
///         Soulbound ERC-721; tokenId = keccak256(name), mirroring the mainnet naming scheme.
contract MockAgentID is ERC721, Ownable {
    error Soulbound();

    constructor(address owner_) ERC721("Mock Agent ID", "MAID") Ownable(owner_) {}

    function mint(address to, string calldata name) external onlyOwner {
        _mint(to, uint256(keccak256(bytes(name))));
    }

    function burn(string calldata name) external onlyOwner {
        _burn(uint256(keccak256(bytes(name))));
    }

    function _update(address to, uint256 tokenId, address auth) internal override returns (address from) {
        from = _ownerOf(tokenId);
        if (from != address(0) && to != address(0)) revert Soulbound(); // only mint / burn
        return super._update(to, tokenId, auth);
    }
}
