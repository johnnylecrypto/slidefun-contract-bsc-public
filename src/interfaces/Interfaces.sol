// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

interface IMemeTokenV1 is IERC20 {
    function metadataURI() external view returns (string memory);
    function burn(uint256 amount) external;
}

interface IBondingCurveV1 {
    enum CurveStatus {
        Trading,
        GraduationPending,
        Migrated
    }

    struct CurveState {
        uint256 virtualEthReserve;
        uint256 virtualTokenReserve;
        uint256 ethOffset;
        uint256 tokenOffset;
        uint256 realEthReserve;
        uint256 saleTokensRemaining;
        uint256 liquidityTokenReserve;
        CurveStatus status;
    }

    function buy(uint256 minTokensOut, uint256 deadline) external payable returns (uint256 tokensOut);

    function sell(uint256 tokenAmount, uint256 minEthOut, uint256 deadline) external returns (uint256 ethOut);

    function quoteBuyExactIn(uint256 ethAmount) external view returns (uint256 tokensOut, uint256 fee);

    function quoteSellExactIn(uint256 tokenAmount) external view returns (uint256 ethOut, uint256 fee);

    function maxBuyInput() external view returns (uint256);

    function migrate() external returns (address pool, uint256 positionId);

    function getState() external view returns (CurveState memory);

    function token() external view returns (address);

    function creator() external view returns (address);

    function factory() external view returns (address);

    function pool() external view returns (address);
}

interface IPumpFactoryV1 {
    function createToken(
        string calldata name,
        string calldata symbol,
        string calldata metadataURI,
        bytes32 userSalt,
        uint256 minInitialTokensOut,
        uint256 deadline
    ) external payable returns (address token, address curve);

    /// @dev The metadata is part of the token's CREATE2 init-code hash, so it must be the real
    ///      values; passing placeholders returns an address that never comes into existence.
    function predictAddresses(
        address creator,
        bytes32 userSalt,
        string calldata name,
        string calldata symbol,
        string calldata metadataURI
    ) external view returns (address token, address curve);

    function getCurve(address token) external view returns (address);

    function tokenCount() external view returns (uint256);

    function isCurve(address curve) external view returns (bool);

    function controller() external view returns (address);

    function migrator() external view returns (address);
}

interface IProtocolController {
    function isPaused() external view returns (bool);

    function hasRole(bytes32 role, address account) external view returns (bool);

    function protocolFeeRecipient() external view returns (address);

    function getProtocolConfig()
        external
        view
        returns (uint256 creationFee, uint256 tradeFeeBps, uint256 graduationEthThreshold, bool paused);
}

interface IUniswapV3Migrator {
    function migrateLiquidity(
        address curve,
        address token,
        uint256 ethAmount,
        uint256 tokenAmount,
        uint160 sqrtPriceX96
    ) external payable returns (address pool, uint256 positionId);

    function locker() external view returns (address);
}
