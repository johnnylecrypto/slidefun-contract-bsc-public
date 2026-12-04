// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {ProtocolErrors} from "./errors/ProtocolErrors.sol";
import {EconomicsConstants} from "./libraries/EconomicsConstants.sol";

/// @title ProtocolController
/// @notice Governance hub: pause, protocol config, and fee recipient metadata.
contract ProtocolController is AccessControl {
    bytes32 public constant DEV_ROLE = keccak256("DEV_ROLE");
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");

    bool public paused;
    address public protocolFeeRecipient;

    uint256 public creationFee;
    uint256 public tradeFeeBps;
    uint256 public graduationEthThreshold;

    event ProtocolPaused(address indexed account);
    event ProtocolUnpaused(address indexed account);
    event ProtocolFeeRecipientUpdated(address indexed oldRecipient, address indexed newRecipient);
    event CreationFeeUpdated(uint256 oldFee, uint256 newFee);
    event TradeFeeBpsUpdated(uint256 oldBps, uint256 newBps);
    event GraduationThresholdUpdated(uint256 oldThreshold, uint256 newThreshold);

    constructor(address owner, address dev, address feeRecipient) {
        if (owner == address(0) || feeRecipient == address(0)) revert ProtocolErrors.InvalidAddress();

        _grantRole(DEFAULT_ADMIN_ROLE, owner);
        _grantRole(DEV_ROLE, owner);
        if (dev != address(0)) {
            _grantRole(DEV_ROLE, dev);
            _grantRole(PAUSER_ROLE, dev);
        }
        _grantRole(PAUSER_ROLE, owner);

        protocolFeeRecipient = feeRecipient;
        creationFee = EconomicsConstants.DEFAULT_CREATION_FEE;
        tradeFeeBps = EconomicsConstants.DEFAULT_TRADE_FEE_BPS;
        graduationEthThreshold = EconomicsConstants.DEFAULT_GRADUATION_ETH_THRESHOLD;
    }

    function isPaused() external view returns (bool) {
        return paused;
    }

    function getProtocolConfig()
        external
        view
        returns (uint256 creationFee_, uint256 tradeFeeBps_, uint256 graduationEthThreshold_, bool paused_)
    {
        return (creationFee, tradeFeeBps, graduationEthThreshold, paused);
    }

    function pause() external onlyRole(PAUSER_ROLE) {
        paused = true;
        emit ProtocolPaused(msg.sender);
    }

    function unpause() external onlyRole(DEV_ROLE) {
        paused = false;
        emit ProtocolUnpaused(msg.sender);
    }

    function setCreationFee(uint256 newFee) external onlyRole(DEV_ROLE) {
        if (newFee == 0) revert ProtocolErrors.ZeroAmount();
        uint256 oldFee = creationFee;
        creationFee = newFee;
        emit CreationFeeUpdated(oldFee, newFee);
    }

    function setTradeFeeBps(uint256 newBps) external onlyRole(DEV_ROLE) {
        if (newBps == 0 || newBps > EconomicsConstants.MAX_TRADE_FEE_BPS) revert ProtocolErrors.FeeTooHigh();
        uint256 oldBps = tradeFeeBps;
        tradeFeeBps = newBps;
        emit TradeFeeBpsUpdated(oldBps, newBps);
    }

    function setGraduationEthThreshold(uint256 newThreshold) external onlyRole(DEV_ROLE) {
        if (newThreshold == 0) revert ProtocolErrors.ZeroAmount();
        uint256 oldThreshold = graduationEthThreshold;
        graduationEthThreshold = newThreshold;
        emit GraduationThresholdUpdated(oldThreshold, newThreshold);
    }

    function setProtocolFeeRecipient(address newRecipient) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (newRecipient == address(0)) revert ProtocolErrors.InvalidAddress();
        address oldRecipient = protocolFeeRecipient;
        protocolFeeRecipient = newRecipient;
        emit ProtocolFeeRecipientUpdated(oldRecipient, newRecipient);
    }
}
