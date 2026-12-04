// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {PumpFactoryV1} from "../../src/PumpFactoryV1.sol";
import {BondingCurveV1} from "../../src/BondingCurveV1.sol";
import {MemeTokenV1} from "../../src/MemeTokenV1.sol";
import {ProtocolController} from "../../src/ProtocolController.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";
import {ProtocolErrors} from "../../src/errors/ProtocolErrors.sol";
import {MockMigrator} from "../mocks/MockMigrator.sol";

contract PumpSystemTest is Test {
    PumpFactoryV1 internal factory;
    ProtocolController internal controller;
    MockMigrator internal migrator;

    address internal admin = makeAddr("admin");
    address internal dev = makeAddr("dev");
    address internal feeRecipient = makeAddr("feeRecipient");
    address internal creator = makeAddr("creator");
    address internal trader = makeAddr("trader");

    function setUp() public {
        controller = new ProtocolController(admin, dev, feeRecipient);
        migrator = new MockMigrator();
        factory = new PumpFactoryV1(address(controller), address(migrator));
        migrator.setFactory(address(factory));
    }

    function test_createToken_withCreationFeeOnly() public {
        vm.deal(creator, 10 ether);
        uint256 feeBefore = feeRecipient.balance;
        vm.prank(creator);
        (address token, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Test", "TST", "ipfs://meta", bytes32("salt1"), 0, block.timestamp + 1 hours
        );

        assertEq(factory.tokenCount(), 1);
        assertEq(factory.getCurve(token), curve);
        assertEq(MemeTokenV1(token).balanceOf(curve), EconomicsConstants.TOTAL_SUPPLY);
        assertEq(feeRecipient.balance, feeBefore + EconomicsConstants.DEFAULT_CREATION_FEE);
    }

    function test_createToken_withInitialBuy() public {
        vm.deal(creator, 10 ether);
        vm.prank(creator);
        (address token, address curve) = factory.createToken{value: 2 ether}(
            "Test", "TST", "ipfs://meta", bytes32("salt2"), 0, block.timestamp + 1 hours
        );

        assertGt(MemeTokenV1(token).balanceOf(creator), 0);
        BondingCurveV1.CurveState memory state = BondingCurveV1(payable(curve)).getState();
        assertGt(state.realEthReserve, 0);
        assertLt(state.saleTokensRemaining, EconomicsConstants.BONDING_CURVE_AMOUNT);
    }

    function test_buyAndSell() public {
        vm.deal(creator, 10 ether);
        vm.prank(creator);
        (address token, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Test", "TST", "ipfs://meta", bytes32("salt3"), 0, block.timestamp + 1 hours
        );

        vm.deal(trader, 10 ether);
        vm.prank(trader);
        uint256 tokensOut = BondingCurveV1(payable(curve)).buy{value: 1 ether}(0, block.timestamp + 1 hours);
        assertGt(tokensOut, 0);

        uint256 traderBalance = MemeTokenV1(token).balanceOf(trader);
        vm.prank(trader);
        MemeTokenV1(token).approve(curve, traderBalance);

        vm.prank(trader);
        uint256 ethOut = BondingCurveV1(payable(curve)).sell(traderBalance / 2, 0, block.timestamp + 1 hours);
        assertGt(ethOut, 0);
    }

    function test_predictAddresses_deterministic() public view {
        (address token1, address curve1) = factory.predictAddresses(creator, bytes32("x"), "N", "S", "uri");
        (address token2, address curve2) = factory.predictAddresses(creator, bytes32("x"), "N", "S", "uri");
        assertEq(token1, token2);
        assertEq(curve1, curve2);
    }

    /// @dev L-01: the prediction is only usable if it matches what createToken actually deploys.
    ///      The metadata feeds the token's CREATE2 init-code hash, so it must be the real values.
    function test_predictAddresses_matchesCreateToken() public {
        (address predictedToken, address predictedCurve) =
            factory.predictAddresses(creator, bytes32("match"), "Real", "RL", "ipfs://real");

        vm.deal(creator, 1 ether);
        vm.prank(creator);
        (address token, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Real", "RL", "ipfs://real", bytes32("match"), 0, block.timestamp + 1 hours
        );

        assertEq(token, predictedToken, "token prediction must match");
        assertEq(curve, predictedCurve, "curve prediction must match");
    }

    function test_predictAddresses_tokenDependsOnMetadata() public view {
        (address tokenA,) = factory.predictAddresses(creator, bytes32("y"), "A", "A", "uri");
        (address tokenB,) = factory.predictAddresses(creator, bytes32("y"), "B", "B", "uri");
        assertTrue(tokenA != tokenB, "metadata is part of the init-code hash");
    }

    function test_revert_insufficientCreationFee() public {
        vm.deal(creator, 1 ether);
        vm.prank(creator);
        vm.expectRevert(ProtocolErrors.InsufficientCreationFee.selector);
        factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE - 1}(
            "Test", "TST", "ipfs://meta", bytes32("salt4"), 0, block.timestamp + 1 hours
        );
    }

    function test_pauseBlocksCreate() public {
        vm.prank(admin);
        controller.pause();

        vm.deal(creator, 10 ether);
        vm.prank(creator);
        vm.expectRevert(ProtocolErrors.ProtocolPaused.selector);
        factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Test", "TST", "ipfs://meta", bytes32("salt5"), 0, block.timestamp + 1 hours
        );
    }

    function test_graduationOnFullSellOut() public {
        vm.deal(creator, 500 ether);
        vm.prank(creator);
        (, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Test", "TST", "ipfs://meta", bytes32("salt6"), 0, block.timestamp + 1 hours
        );

        uint256 maxEth = BondingCurveV1(payable(curve)).maxBuyInput();
        vm.deal(creator, maxEth + 1 ether);
        vm.prank(creator);
        BondingCurveV1(payable(curve)).buy{value: maxEth}(0, block.timestamp + 1 hours);

        BondingCurveV1.CurveState memory state = BondingCurveV1(payable(curve)).getState();
        assertEq(uint256(state.status), uint256(BondingCurveV1.CurveStatus.GraduationPending));
    }

    function test_migrate_withMock() public {
        address lockerAddr = makeAddr("locker");
        migrator.setLocker(lockerAddr);

        vm.deal(creator, 500 ether);
        vm.prank(creator);
        (, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Test", "TST", "ipfs://meta", bytes32("salt7"), 0, block.timestamp + 1 hours
        );

        uint256 maxEth = BondingCurveV1(payable(curve)).maxBuyInput();
        vm.deal(creator, maxEth + 1 ether);
        vm.prank(creator);
        BondingCurveV1(payable(curve)).buy{value: maxEth}(0, block.timestamp + 1 hours);

        (address migratedPool, uint256 positionId) = BondingCurveV1(payable(curve)).migrate();
        assertTrue(migratedPool != address(0));
        assertEq(positionId, 1);
        assertEq(
            uint256(BondingCurveV1(payable(curve)).getState().status), uint256(BondingCurveV1.CurveStatus.Migrated)
        );
    }

    function test_migrate_worksWhenPaused() public {
        address lockerAddr = makeAddr("locker-paused");
        migrator.setLocker(lockerAddr);

        vm.deal(creator, 500 ether);
        vm.prank(creator);
        (, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "PauseMig", "PMG", "ipfs://pmg", bytes32("salt-pause-mig"), 0, block.timestamp + 1 hours
        );

        uint256 maxEth = BondingCurveV1(payable(curve)).maxBuyInput();
        vm.deal(creator, maxEth + 1 ether);
        vm.prank(creator);
        BondingCurveV1(payable(curve)).buy{value: maxEth}(0, block.timestamp + 1 hours);

        vm.prank(admin);
        controller.pause();

        // Pause blocks buy/sell/create, but graduated funds must still be migratable.
        (address migratedPool,) = BondingCurveV1(payable(curve)).migrate();
        assertTrue(migratedPool != address(0));
        assertEq(
            uint256(BondingCurveV1(payable(curve)).getState().status), uint256(BondingCurveV1.CurveStatus.Migrated)
        );
    }

    function test_configChangeAppliesOnlyToNewTokens() public {
        vm.deal(creator, 20 ether);

        vm.prank(creator);
        (, address curveOld) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Old", "OLD", "ipfs://old", bytes32("salt-old"), 0, block.timestamp + 1 hours
        );
        assertEq(BondingCurveV1(payable(curveOld)).tradeFeeBps(), EconomicsConstants.DEFAULT_TRADE_FEE_BPS);
        assertEq(
            BondingCurveV1(payable(curveOld)).graduationEthThreshold(),
            EconomicsConstants.DEFAULT_GRADUATION_ETH_THRESHOLD
        );

        vm.prank(dev);
        controller.setTradeFeeBps(200);
        vm.prank(dev);
        controller.setGraduationEthThreshold(5 ether);

        vm.prank(creator);
        (, address curveNew) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "New", "NEW", "ipfs://new", bytes32("salt-new"), 0, block.timestamp + 1 hours
        );
        assertEq(BondingCurveV1(payable(curveNew)).tradeFeeBps(), 200);
        assertEq(BondingCurveV1(payable(curveNew)).graduationEthThreshold(), 5 ether);

        assertEq(BondingCurveV1(payable(curveOld)).tradeFeeBps(), EconomicsConstants.DEFAULT_TRADE_FEE_BPS);
        assertEq(
            BondingCurveV1(payable(curveOld)).graduationEthThreshold(),
            EconomicsConstants.DEFAULT_GRADUATION_ETH_THRESHOLD
        );
    }

    function test_revert_plainEthDonateDoesNotInflateReserve() public {
        vm.deal(creator, 10 ether);
        vm.prank(creator);
        (, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Donate", "DON", "ipfs://don", bytes32("salt-donate"), 0, block.timestamp + 1 hours
        );

        BondingCurveV1.CurveState memory beforeState = BondingCurveV1(payable(curve)).getState();
        assertEq(beforeState.realEthReserve, 0);
        assertEq(uint256(beforeState.status), uint256(BondingCurveV1.CurveStatus.Trading));

        vm.deal(trader, 5 ether);
        (bool success,) = curve.call{value: 5 ether}("");
        assertFalse(success, "plain ETH transfer must revert without receive()");

        BondingCurveV1.CurveState memory afterState = BondingCurveV1(payable(curve)).getState();
        assertEq(afterState.realEthReserve, 0);
        assertEq(uint256(afterState.status), uint256(BondingCurveV1.CurveStatus.Trading));
        assertEq(curve.balance, 0);
    }
}
