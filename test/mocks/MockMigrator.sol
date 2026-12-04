// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IUniswapV3Migrator} from "../../src/interfaces/Interfaces.sol";

contract MockMigrator is IUniswapV3Migrator {
    address public factory;
    address public locker;

    function setFactory(address factory_) external {
        require(factory == address(0), "set");
        factory = factory_;
    }

    function setLocker(address locker_) external {
        locker = locker_;
    }

    function migrateLiquidity(address, address, uint256, uint256, uint160)
        external
        payable
        returns (address pool, uint256 positionId)
    {
        return (address(uint160(uint256(keccak256("pool")))), 1);
    }
}
