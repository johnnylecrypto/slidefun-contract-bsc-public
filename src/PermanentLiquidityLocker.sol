// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";

import {INonfungiblePositionManager} from "./interfaces/IUniswapV3.sol";
import {ProtocolErrors} from "./errors/ProtocolErrors.sol";

/// @title PermanentLiquidityLocker
/// @notice Receives Uniswap v3 position NFTs permanently. No withdrawal / decreaseLiquidity in V1.
///         Admin may collect trading fees only via the position manager.
contract PermanentLiquidityLocker is IERC721Receiver, AccessControl, ReentrancyGuard {
    INonfungiblePositionManager public immutable positionManager;

    event PositionLocked(uint256 indexed positionId, address indexed from);
    event FeesCollected(uint256 indexed positionId, address indexed recipient, uint256 amount0, uint256 amount1);

    constructor(address admin, address positionManager_) {
        if (admin == address(0) || positionManager_ == address(0)) revert ProtocolErrors.InvalidAddress();
        positionManager = INonfungiblePositionManager(positionManager_);
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
    }

    function onERC721Received(address, address from, uint256 tokenId, bytes calldata)
        external
        override
        returns (bytes4)
    {
        emit PositionLocked(tokenId, from);
        return IERC721Receiver.onERC721Received.selector;
    }

    /// @notice Collect accrued Uniswap v3 trading fees for a locked position. Does not unlock principal.
    function collectFees(uint256 tokenId, address recipient)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
        nonReentrant
        returns (uint256 amount0, uint256 amount1)
    {
        if (recipient == address(0)) revert ProtocolErrors.InvalidAddress();

        (amount0, amount1) = positionManager.collect(
            INonfungiblePositionManager.CollectParams({
                tokenId: tokenId, recipient: recipient, amount0Max: type(uint128).max, amount1Max: type(uint128).max
            })
        );

        emit FeesCollected(tokenId, recipient, amount0, amount1);
    }
}
