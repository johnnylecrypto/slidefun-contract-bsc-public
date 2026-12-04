// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";

import {UniswapV3Migrator} from "../../src/UniswapV3Migrator.sol";
import {PermanentLiquidityLocker} from "../../src/PermanentLiquidityLocker.sol";
import {ProtocolController} from "../../src/ProtocolController.sol";
import {ProtocolErrors} from "../../src/errors/ProtocolErrors.sol";
import {INonfungiblePositionManager} from "../../src/interfaces/IUniswapV3.sol";

contract MockPositionManagerCollect {
    uint256 public lastTokenId;
    address public lastRecipient;
    uint256 public amount0Return = 11;
    uint256 public amount1Return = 22;

    function collect(INonfungiblePositionManager.CollectParams calldata params)
        external
        payable
        returns (uint256 amount0, uint256 amount1)
    {
        lastTokenId = params.tokenId;
        lastRecipient = params.recipient;
        return (amount0Return, amount1Return);
    }
}

contract SecurityPatchesTest is Test {
    address internal admin = makeAddr("admin");
    address internal stranger = makeAddr("stranger");
    address internal recipient = makeAddr("recipient");

    ProtocolController internal controller;
    MockPositionManagerCollect internal npm;
    PermanentLiquidityLocker internal locker;
    UniswapV3Migrator internal migrator;

    function setUp() public {
        controller = new ProtocolController(admin, admin, admin);
        npm = new MockPositionManagerCollect();
        locker = new PermanentLiquidityLocker(admin, address(npm));
        migrator = new UniswapV3Migrator(
            address(npm),
            makeAddr("v3Factory"),
            makeAddr("weth"),
            address(locker),
            address(controller),
            address(0),
            10_000
        );
    }

    function test_setFactory_onlyDeployer() public {
        address factory = makeAddr("factory");

        vm.prank(stranger);
        vm.expectRevert(ProtocolErrors.UnauthorizedCaller.selector);
        migrator.setFactory(factory);

        migrator.setFactory(factory);
        assertEq(migrator.factory(), factory);

        vm.expectRevert(ProtocolErrors.InvalidStatus.selector);
        migrator.setFactory(makeAddr("other"));
    }

    function test_collectFees_onlyAdmin() public {
        vm.prank(stranger);
        vm.expectRevert();
        locker.collectFees(7, recipient);

        vm.prank(admin);
        (uint256 amount0, uint256 amount1) = locker.collectFees(7, recipient);
        assertEq(amount0, 11);
        assertEq(amount1, 22);
        assertEq(npm.lastTokenId(), 7);
        assertEq(npm.lastRecipient(), recipient);
    }

    function test_collectFees_revertZeroRecipient() public {
        vm.prank(admin);
        vm.expectRevert(ProtocolErrors.InvalidAddress.selector);
        locker.collectFees(1, address(0));
    }

    function test_locker_acceptsNftAndKeepsOwnership() public {
        MockNft nft = new MockNft();
        nft.mint(address(this), 99);
        nft.safeTransferFrom(address(this), address(locker), 99);
        assertEq(nft.ownerOf(99), address(locker));
    }
}

contract MockNft {
    mapping(uint256 => address) public ownerOf;
    mapping(address => mapping(address => bool)) public isApprovedForAll;

    function mint(address to, uint256 id) external {
        ownerOf[id] = to;
    }

    function safeTransferFrom(address from, address to, uint256 id) external {
        require(ownerOf[id] == from, "not owner");
        ownerOf[id] = to;
        bytes4 retval = IERC721Receiver(to).onERC721Received(msg.sender, from, id, "");
        require(retval == IERC721Receiver.onERC721Received.selector, "bad receiver");
    }
}
