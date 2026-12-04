// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Minimal view of the Agent ID registry (ERC-721, soulbound). Only `balanceOf` is used.
interface IAgentID {
    function balanceOf(address owner) external view returns (uint256);
}

/// @title AgentGate
/// @notice On-chain gate for Agent ID holders. Holders register once, then check in at most once per UTC day.
///         The backend listens to the events and unlocks perks (fee rebates, badges) for verified wallets.
/// @dev No owner, no admin, no pause, no upgrade path, and the contract never holds or moves funds
///      (it has no payable functions). The only external dependency is the immutable Agent ID registry.
contract AgentGate {
    struct Profile {
        uint64 registeredAt; // 0 = never registered
        uint32 lastCheckInDay; // UTC day number (timestamp / 1 days)
        uint32 streak; // consecutive days checked in
        uint32 totalCheckIns;
    }

    IAgentID public immutable agentId;

    mapping(address => Profile) private _profiles;
    uint256 public totalRegistered;

    event Registered(address indexed user, uint64 at);
    event CheckedIn(address indexed user, uint32 day, uint32 streak, uint32 totalCheckIns);

    error InvalidRegistry();
    error NoAgentID();
    error AlreadyRegistered();
    error NotRegistered();
    error AlreadyCheckedIn();

    constructor(address agentId_) {
        if (agentId_.code.length == 0) revert InvalidRegistry();
        agentId = IAgentID(agentId_);
    }

    /// @notice Register msg.sender. Requires holding at least one Agent ID.
    function register() external {
        if (agentId.balanceOf(msg.sender) == 0) revert NoAgentID();
        Profile storage p = _profiles[msg.sender];
        if (p.registeredAt != 0) revert AlreadyRegistered();
        p.registeredAt = uint64(block.timestamp);
        unchecked {
            ++totalRegistered;
        }
        emit Registered(msg.sender, uint64(block.timestamp));
    }

    /// @notice Once per UTC day. Requires a registered wallet that still holds an Agent ID.
    function checkIn() external {
        Profile storage p = _profiles[msg.sender];
        if (p.registeredAt == 0) revert NotRegistered();
        if (agentId.balanceOf(msg.sender) == 0) revert NoAgentID();

        uint32 day = uint32(block.timestamp / 1 days);
        if (p.lastCheckInDay >= day) revert AlreadyCheckedIn();

        p.streak = (p.lastCheckInDay != 0 && p.lastCheckInDay + 1 == day) ? p.streak + 1 : 1;
        p.lastCheckInDay = day;
        unchecked {
            ++p.totalCheckIns;
        }
        emit CheckedIn(msg.sender, day, p.streak, p.totalCheckIns);
    }

    /// @notice True if the wallet registered and still holds an Agent ID.
    function isVerified(address user) external view returns (bool) {
        return _profiles[user].registeredAt != 0 && agentId.balanceOf(user) > 0;
    }

    function profileOf(address user) external view returns (Profile memory) {
        return _profiles[user];
    }
}
