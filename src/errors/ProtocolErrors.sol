// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

library ProtocolErrors {
    error ZeroAmount();
    error DeadlineExpired();
    error SlippageExceeded();
    error CurveNotTrading();
    error CurveNotReadyForMigration();
    error CurveCapacityExceeded(uint256 maxEthIn);
    error InsufficientReserve();
    error AlreadyMigrated();
    error UnauthorizedCurve();
    error UnauthorizedCaller();
    error InvalidPoolConfiguration();
    error PoolPriceMismatch();
    error PoolNotEmpty();
    error ProtocolPaused();
    error FeeTooHigh();
    error InvalidAddress();
    error InsufficientCreationFee();
    error DuplicateSalt();
    error UnexpectedAmount();
    error TradeTooSmall();
    error TransferFailed();
    error InvalidStatus();
    error RescueNotUnlocked(uint256 unlocksAt);
}
