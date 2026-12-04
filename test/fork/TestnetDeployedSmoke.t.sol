// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {stdJson} from "forge-std/StdJson.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";

import {PumpFactoryV1} from "../../src/PumpFactoryV1.sol";
import {BondingCurveV1} from "../../src/BondingCurveV1.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";

interface IUniswapV3Pool {
    function liquidity() external view returns (uint128);
}

/// @notice Fork E2E against deployed Robinhood testnet (46630) contracts.
contract TestnetDeployedSmokeTest is Test {
    using stdJson for string;

    address internal constant FACTORY = 0x8C21Bc45a56BE164b70C297035cf4241c1750b41;
    address internal constant POSITION_MANAGER = 0xFFe6CFc4f759b65f9B62c9D05A9E21a78cE93e12;
    address internal constant LOCKER = 0x6c6B213112275a90D5556913a6D48058C07BB939;

    address internal trader = makeAddr("trader");

    function setUp() public {
        string memory rpc = vm.envOr("ROBINHOOD_TESTNET_RPC_URL", string("robinhood_testnet"));
        vm.createSelectFork(rpc);
    }

    function test_deployed_fullMigrationFlow() public {
        PumpFactoryV1 factory = PumpFactoryV1(FACTORY);

        vm.deal(trader, 10 ether);
        bytes32 salt = keccak256(abi.encodePacked("fork-smoke", block.timestamp, trader));
        uint256 deadline = block.timestamp + 1 hours;

        vm.startPrank(trader);
        (address token, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "SlideSmoke", "SMOKE", "ipfs://slidefun-smoke-test", salt, 0, deadline
        );

        assertEq(BondingCurveV1(payable(curve)).pool(), address(0), "pool deferred to migrate");

        uint256 maxEth = BondingCurveV1(payable(curve)).maxBuyInput();
        BondingCurveV1(payable(curve)).buy{value: maxEth}(0, deadline);

        BondingCurveV1.CurveState memory preMigrate = BondingCurveV1(payable(curve)).getState();
        assertEq(uint256(preMigrate.status), uint256(BondingCurveV1.CurveStatus.GraduationPending));

        (address migratedPool, uint256 positionId) = BondingCurveV1(payable(curve)).migrate();
        vm.stopPrank();

        address pool = migratedPool;
        assertEq(BondingCurveV1(payable(curve)).pool(), pool);
        assertGt(positionId, 0);
        assertEq(IERC721(POSITION_MANAGER).ownerOf(positionId), LOCKER);
        assertGt(IUniswapV3Pool(pool).liquidity(), 0);
        assertEq(
            uint256(BondingCurveV1(payable(curve)).getState().status), uint256(BondingCurveV1.CurveStatus.Migrated)
        );

        emit log_named_address("token", token);
        emit log_named_address("curve", curve);
        emit log_named_address("pool", pool);
        emit log_named_uint("positionId", positionId);
        emit log_named_uint("maxBuyEth", maxEth);
    }
}
