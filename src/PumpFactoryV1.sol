// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Create2} from "@openzeppelin/contracts/utils/Create2.sol";

import {MemeTokenV1} from "./MemeTokenV1.sol";
import {BondingCurveV1} from "./BondingCurveV1.sol";
import {EconomicsConstants} from "./libraries/EconomicsConstants.sol";
import {EconomicsMath} from "./libraries/EconomicsMath.sol";
import {ProtocolErrors} from "./errors/ProtocolErrors.sol";
import {IProtocolController} from "./interfaces/Interfaces.sol";

/// @title PumpFactoryV1
/// @notice Deploys meme tokens and bonding curves with deterministic CREATE2 addresses.
contract PumpFactoryV1 {
    event TokenCreated(
        address indexed token,
        address indexed curve,
        address indexed creator,
        string name,
        string symbol,
        string metadataURI,
        bytes32 configHash,
        address pool
    );

    address public immutable controller;
    address public immutable migrator;

    uint256 public tokenCount;

    mapping(address => address) public curveByToken;
    mapping(address => address) public tokenByCurve;
    mapping(address => address) public creatorByToken;
    mapping(bytes32 => bool) public saltUsed;

    constructor(address controller_, address migrator_) {
        if (controller_ == address(0) || migrator_ == address(0)) {
            revert ProtocolErrors.InvalidAddress();
        }

        controller = controller_;
        migrator = migrator_;
    }

    function createToken(
        string calldata name,
        string calldata symbol,
        string calldata metadataURI,
        bytes32 userSalt,
        uint256 minInitialTokensOut,
        uint256 deadline
    ) external payable returns (address tokenAddr, address curveAddr) {
        (uint256 creationFee_, uint256 tradeFeeBps_, uint256 graduationEthThreshold_, bool paused_) =
            IProtocolController(controller).getProtocolConfig();
        if (paused_) revert ProtocolErrors.ProtocolPaused();
        if (msg.value < creationFee_) revert ProtocolErrors.InsufficientCreationFee();

        bytes32 salt = keccak256(abi.encodePacked(msg.sender, userSalt));
        if (saltUsed[salt]) revert ProtocolErrors.DuplicateSalt();

        _sendEth(IProtocolController(controller).protocolFeeRecipient(), creationFee_);

        uint256 initialBuyEth = msg.value - creationFee_;

        // Both addresses come from the deployments themselves rather than a parallel prediction, so
        // there is no second derivation that could drift from what was actually deployed.
        bytes memory curveBytecode = abi.encodePacked(type(BondingCurveV1).creationCode, abi.encode());
        curveAddr = Create2.deploy(0, salt, curveBytecode);

        bytes memory tokenBytecode =
            abi.encodePacked(type(MemeTokenV1).creationCode, abi.encode(name, symbol, metadataURI, curveAddr));
        bytes32 tokenSalt = keccak256(abi.encodePacked(salt, "TOKEN"));
        tokenAddr = Create2.deploy(0, tokenSalt, tokenBytecode);

        uint160 terminalSqrtPriceX96_ = EconomicsMath.terminalSqrtPriceX96(graduationEthThreshold_);

        // The pool is created inside migrate(), so it cannot be price-griefed while the curve trades.
        BondingCurveV1(payable(curveAddr))
            .initialize(
                address(this),
                tokenAddr,
                msg.sender,
                controller,
                migrator,
                address(0),
                terminalSqrtPriceX96_,
                tradeFeeBps_,
                graduationEthThreshold_,
                EconomicsConstants.TO_DEX_LIQUIDITY_BPS
            );

        saltUsed[salt] = true;
        curveByToken[tokenAddr] = curveAddr;
        tokenByCurve[curveAddr] = tokenAddr;
        creatorByToken[tokenAddr] = msg.sender;
        tokenCount++;

        bytes32 tokenConfigHash = EconomicsMath.configHash(creationFee_, tradeFeeBps_, graduationEthThreshold_);
        emit TokenCreated(tokenAddr, curveAddr, msg.sender, name, symbol, metadataURI, tokenConfigHash, address(0));

        if (initialBuyEth > 0) {
            BondingCurveV1(payable(curveAddr)).initialBuyFor{value: initialBuyEth}(
                msg.sender, minInitialTokensOut, deadline
            );
        }
    }

    function predictAddresses(
        address creator,
        bytes32 userSalt,
        string memory name,
        string memory symbol,
        string memory metadataURI
    ) public view returns (address token, address curve) {
        bytes32 salt = keccak256(abi.encodePacked(creator, userSalt));

        bytes memory curveBytecode = abi.encodePacked(type(BondingCurveV1).creationCode, abi.encode());
        curve = Create2.computeAddress(salt, keccak256(curveBytecode), address(this));

        bytes memory tokenBytecode =
            abi.encodePacked(type(MemeTokenV1).creationCode, abi.encode(name, symbol, metadataURI, curve));
        bytes32 tokenSalt = keccak256(abi.encodePacked(salt, "TOKEN"));
        token = Create2.computeAddress(tokenSalt, keccak256(tokenBytecode), address(this));
    }

    function getCurve(address token) external view returns (address) {
        return curveByToken[token];
    }

    function isCurve(address curve) external view returns (bool) {
        return tokenByCurve[curve] != address(0);
    }

    function _sendEth(address to, uint256 amount) private {
        (bool success,) = to.call{value: amount}("");
        if (!success) revert ProtocolErrors.TransferFailed();
    }
}
