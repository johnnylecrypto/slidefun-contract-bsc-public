// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";

import {PumpFactoryV1} from "../../src/PumpFactoryV1.sol";
import {BondingCurveV1} from "../../src/BondingCurveV1.sol";
import {MemeTokenV1} from "../../src/MemeTokenV1.sol";
import {ProtocolController} from "../../src/ProtocolController.sol";
import {UniswapV3Migrator} from "../../src/UniswapV3Migrator.sol";
import {PermanentLiquidityLocker} from "../../src/PermanentLiquidityLocker.sol";
import {EconomicsConstants} from "../../src/libraries/EconomicsConstants.sol";
import {EconomicsMath} from "../../src/libraries/EconomicsMath.sol";
import {ProtocolErrors} from "../../src/errors/ProtocolErrors.sol";
import {MockMigrator} from "../mocks/MockMigrator.sol";

contract MockERC721 is ERC721 {
    constructor() ERC721("MockPos", "MPOS") {}

    function mint(address to, uint256 id) external {
        _mint(to, id);
    }
}

/// @notice End-to-end pre-migration readiness: deploy all contracts, trade, fees, governance, graduation gate.
contract ProtocolPreMigrationReadinessTest is Test {
    ProtocolController internal controller;
    PermanentLiquidityLocker internal locker;
    UniswapV3Migrator internal uniswapMigrator;
    MockMigrator internal mockMigrator;
    PumpFactoryV1 internal factory;

    address internal owner = makeAddr("owner");
    address internal dev = makeAddr("dev");
    address internal feeRecipient = makeAddr("feeRecipient");
    address internal creator = makeAddr("creator");
    address internal trader = makeAddr("trader");
    address internal stranger = makeAddr("stranger");

    uint256 internal constant TRADE_FEE_BPS = EconomicsConstants.DEFAULT_TRADE_FEE_BPS;
    uint256 internal constant GRAD_ETH = EconomicsConstants.DEFAULT_GRADUATION_ETH_THRESHOLD;

    function setUp() public {
        controller = new ProtocolController(owner, dev, feeRecipient);
        address npm = makeAddr("npm");
        locker = new PermanentLiquidityLocker(owner, npm);
        uniswapMigrator = new UniswapV3Migrator(
            npm, makeAddr("v3Factory"), makeAddr("weth"), address(locker), address(controller), address(0), 10_000
        );
        mockMigrator = new MockMigrator();
        factory = new PumpFactoryV1(address(controller), address(mockMigrator));

        // Migrator.setFactory is deployer-gated; this test contract is the deployer.
        uniswapMigrator.setFactory(address(factory));
        mockMigrator.setFactory(address(factory));
    }

    // -------------------------------------------------------------------------
    // A→Z: single narrative test for prod readiness (no migrate)
    // -------------------------------------------------------------------------
    function test_AZ_preMigration_protocolReadiness() public {
        _sectionDeployAndWiring();
        _sectionEconomicsSnapshot();
        _sectionLockerAndMigratorDeploy();
        _sectionCreateTokenAndFees();
        _sectionBuySellQuotesAndFees();
        _sectionGovernancePauseAndConfigIsolation();
        _sectionGraduationGateWithoutMigrate();
        _sectionFeeRecipientLiveBalance();
    }

    // -------------------------------------------------------------------------
    // Sections
    // -------------------------------------------------------------------------

    function _sectionDeployAndWiring() internal view {
        assertEq(factory.controller(), address(controller));
        assertEq(factory.migrator(), address(mockMigrator));
        assertEq(mockMigrator.factory(), address(factory));
        assertEq(uniswapMigrator.factory(), address(factory));
        assertEq(address(uniswapMigrator.locker()), address(locker));
        assertEq(uniswapMigrator.controller(), address(controller));
        assertEq(uniswapMigrator.deployer(), address(this));
        assertEq(uniswapMigrator.poolFee(), 10_000);
        assertTrue(locker.hasRole(locker.DEFAULT_ADMIN_ROLE(), owner));
        assertEq(address(locker.positionManager()), address(uniswapMigrator.positionManager()));
        assertEq(controller.protocolFeeRecipient(), feeRecipient);
    }

    function _sectionEconomicsSnapshot() internal view {
        (uint256 creationFee, uint256 tradeFeeBps, uint256 gradThreshold, bool paused) = controller.getProtocolConfig();

        assertEq(creationFee, EconomicsConstants.DEFAULT_CREATION_FEE);
        assertEq(tradeFeeBps, TRADE_FEE_BPS);
        assertEq(gradThreshold, GRAD_ETH);
        assertFalse(paused);

        assertEq(EconomicsMath.ethOffset(GRAD_ETH), GRAD_ETH / 3);
        assertEq(EconomicsMath.virtualEthReserveInit(GRAD_ETH), GRAD_ETH / 3);
        assertEq(EconomicsMath.endMarketCapEth(GRAD_ETH), 15 ether);

        bytes32 expectedHash =
            EconomicsMath.configHash(EconomicsConstants.DEFAULT_CREATION_FEE, TRADE_FEE_BPS, GRAD_ETH);
        assertTrue(expectedHash != bytes32(0));
    }

    function _sectionLockerAndMigratorDeploy() internal {
        MockERC721 nft = new MockERC721();
        nft.mint(address(this), 42);
        nft.safeTransferFrom(address(this), address(locker), 42);
        assertEq(nft.ownerOf(42), address(locker));
    }

    function _sectionCreateTokenAndFees() internal {
        uint256 feeBefore = feeRecipient.balance;
        uint256 deadline = block.timestamp + 1 hours;

        vm.deal(creator, 10 ether);
        vm.startPrank(creator);

        (address predictedToken, address predictedCurve) =
            factory.predictAddresses(creator, bytes32("salt-az"), "AZCoin", "AZ", "ipfs://az");

        (address token, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "AZCoin", "AZ", "ipfs://az", bytes32("salt-az"), 0, deadline
        );
        vm.stopPrank();

        assertEq(token, predictedToken);
        assertEq(curve, predictedCurve);
        assertEq(factory.tokenCount(), 1);
        assertEq(factory.getCurve(token), curve);
        assertTrue(factory.isCurve(curve));
        assertEq(factory.creatorByToken(token), creator);

        assertEq(feeRecipient.balance, feeBefore + EconomicsConstants.DEFAULT_CREATION_FEE);
        assertEq(MemeTokenV1(token).totalSupply(), EconomicsConstants.TOTAL_SUPPLY);
        assertEq(MemeTokenV1(token).balanceOf(curve), EconomicsConstants.TOTAL_SUPPLY);
        assertEq(MemeTokenV1(token).bondingCurve(), curve);
        // The pool is only created at migrate(), so there is nothing to grief while the curve trades.
        assertEq(BondingCurveV1(payable(curve)).pool(), address(0));

        BondingCurveV1.CurveState memory s = BondingCurveV1(payable(curve)).getState();
        assertEq(uint256(s.status), uint256(BondingCurveV1.CurveStatus.Trading));
        assertEq(s.saleTokensRemaining, EconomicsConstants.BONDING_CURVE_AMOUNT);
        assertEq(s.liquidityTokenReserve, EconomicsConstants.LIQUIDITY_ALLOCATION);
        assertEq(s.realEthReserve, 0);
        assertEq(BondingCurveV1(payable(curve)).tradeFeeBps(), TRADE_FEE_BPS);
        assertEq(BondingCurveV1(payable(curve)).graduationEthThreshold(), GRAD_ETH);
        assertEq(BondingCurveV1(payable(curve)).toDexLiquidityBps(), EconomicsConstants.TO_DEX_LIQUIDITY_BPS);
    }

    function _sectionBuySellQuotesAndFees() internal {
        uint256 deadline = block.timestamp + 1 hours;

        vm.deal(creator, 10 ether);
        vm.prank(creator);
        (address token, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Trade", "TRD", "ipfs://trade", bytes32("salt-trade"), 0, deadline
        );

        uint256 feeBefore = feeRecipient.balance;
        uint256 buyEth = 0.05 ether;

        (uint256 quotedTokens, uint256 quotedBuyFee) = BondingCurveV1(payable(curve)).quoteBuyExactIn(buyEth);

        vm.deal(trader, 10 ether);
        vm.prank(trader);
        uint256 tokensOut = BondingCurveV1(payable(curve)).buy{value: buyEth}(quotedTokens, deadline);

        assertEq(tokensOut, quotedTokens);
        assertEq(MemeTokenV1(token).balanceOf(trader), tokensOut);
        assertEq(feeRecipient.balance, feeBefore + quotedBuyFee);

        uint256 sellAmount = tokensOut / 2;
        (uint256 quotedEth, uint256 quotedSellFee) = BondingCurveV1(payable(curve)).quoteSellExactIn(sellAmount);

        vm.startPrank(trader);
        MemeTokenV1(token).approve(curve, sellAmount);
        uint256 ethBefore = trader.balance;
        uint256 ethOut = BondingCurveV1(payable(curve)).sell(sellAmount, quotedEth, deadline);
        vm.stopPrank();

        assertEq(ethOut, quotedEth);
        assertEq(trader.balance, ethBefore + ethOut);
        assertEq(feeRecipient.balance, feeBefore + quotedBuyFee + quotedSellFee);

        BondingCurveV1.CurveState memory afterSell = BondingCurveV1(payable(curve)).getState();
        assertEq(uint256(afterSell.status), uint256(BondingCurveV1.CurveStatus.Trading));
        assertGt(afterSell.realEthReserve, 0);

        assertEq(MemeTokenV1(token).totalSupply(), EconomicsConstants.TOTAL_SUPPLY);
        assertEq(
            MemeTokenV1(token).balanceOf(curve) + MemeTokenV1(token).balanceOf(trader), EconomicsConstants.TOTAL_SUPPLY
        );
    }

    function _sectionGovernancePauseAndConfigIsolation() internal {
        uint256 deadline = block.timestamp + 1 hours;

        vm.deal(creator, 10 ether);
        vm.prank(creator);
        (, address curveOld) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Old", "OLD", "ipfs://old", bytes32("salt-old"), 0, deadline
        );

        vm.prank(dev);
        controller.setTradeFeeBps(200);
        vm.prank(dev);
        controller.setGraduationEthThreshold(5 ether);

        vm.deal(creator, 10 ether);
        vm.prank(creator);
        (, address curveNew) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "New", "NEW", "ipfs://new", bytes32("salt-new"), 0, deadline
        );

        assertEq(BondingCurveV1(payable(curveOld)).tradeFeeBps(), TRADE_FEE_BPS);
        assertEq(BondingCurveV1(payable(curveNew)).tradeFeeBps(), 200);

        vm.prank(dev);
        controller.pause();

        vm.deal(stranger, 1 ether);
        vm.prank(stranger);
        vm.expectRevert(ProtocolErrors.ProtocolPaused.selector);
        factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "X", "X", "ipfs://x", bytes32("salt-x"), 0, deadline
        );

        vm.deal(trader, 1 ether);
        vm.prank(trader);
        vm.expectRevert(ProtocolErrors.ProtocolPaused.selector);
        BondingCurveV1(payable(curveNew)).buy{value: 0.01 ether}(0, deadline);

        vm.prank(dev);
        controller.unpause();

        vm.prank(stranger);
        vm.expectRevert();
        controller.setProtocolFeeRecipient(makeAddr("hacker"));
    }

    function _sectionGraduationGateWithoutMigrate() internal {
        uint256 deadline = block.timestamp + 1 hours;

        vm.deal(creator, 500 ether);
        vm.prank(creator);
        (address token, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Grad", "GRD", "ipfs://grad", bytes32("salt-grad"), 0, deadline
        );

        uint256 maxEth = BondingCurveV1(payable(curve)).maxBuyInput();
        vm.deal(creator, maxEth + 1 ether);
        vm.prank(creator);
        BondingCurveV1(payable(curve)).buy{value: maxEth}(0, deadline);

        BondingCurveV1.CurveState memory graduated = BondingCurveV1(payable(curve)).getState();
        assertEq(uint256(graduated.status), uint256(BondingCurveV1.CurveStatus.GraduationPending));
        assertEq(graduated.saleTokensRemaining, 0);
        assertGe(graduated.realEthReserve, GRAD_ETH);

        vm.deal(trader, 1 ether);
        vm.prank(trader);
        vm.expectRevert(ProtocolErrors.CurveNotTrading.selector);
        BondingCurveV1(payable(curve)).buy{value: 0.01 ether}(0, deadline);

        vm.startPrank(trader);
        MemeTokenV1(token).approve(curve, 1 ether);
        vm.expectRevert(ProtocolErrors.CurveNotTrading.selector);
        BondingCurveV1(payable(curve)).sell(1 ether, 0, deadline);
        vm.stopPrank();

        assertEq(MemeTokenV1(token).balanceOf(curve), graduated.liquidityTokenReserve + graduated.saleTokensRemaining);
    }

    function _sectionFeeRecipientLiveBalance() internal view {
        // Fees are forwarded immediately; no claim step remains.
        assertGt(feeRecipient.balance, 0);
        assertEq(controller.protocolFeeRecipient(), feeRecipient);
    }

    // -------------------------------------------------------------------------
    // Focused edge-case tests
    // -------------------------------------------------------------------------

    function test_revert_duplicateSalt() public {
        uint256 deadline = block.timestamp + 1 hours;
        vm.deal(creator, 2 ether);

        vm.startPrank(creator);
        factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "A", "A", "ipfs://a", bytes32("dup"), 0, deadline
        );
        vm.expectRevert(ProtocolErrors.DuplicateSalt.selector);
        factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "B", "B", "ipfs://b", bytes32("dup"), 0, deadline
        );
        vm.stopPrank();
    }

    function test_revert_insufficientCreationFee() public {
        vm.deal(creator, 1 ether);
        vm.prank(creator);
        vm.expectRevert(ProtocolErrors.InsufficientCreationFee.selector);
        factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE - 1}(
            "Cheap", "CHP", "ipfs://cheap", bytes32("cheap"), 0, block.timestamp + 1 hours
        );
    }

    function test_revert_buySlippageExceeded() public {
        uint256 deadline = block.timestamp + 1 hours;
        vm.deal(creator, 1 ether);
        vm.prank(creator);
        (, address curve) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE}(
            "Slip", "SLP", "ipfs://slip", bytes32("slip"), 0, deadline
        );

        (uint256 tokens,) = BondingCurveV1(payable(curve)).quoteBuyExactIn(0.01 ether);
        vm.deal(trader, 1 ether);
        vm.prank(trader);
        vm.expectRevert(ProtocolErrors.SlippageExceeded.selector);
        BondingCurveV1(payable(curve)).buy{value: 0.01 ether}(tokens + 1, deadline);
    }

    function test_initialBuyBundledInCreate() public {
        uint256 deadline = block.timestamp + 1 hours;
        uint256 initialBuy = 0.02 ether;

        vm.deal(creator, 1 ether);
        vm.prank(creator);
        (address token,) = factory.createToken{value: EconomicsConstants.DEFAULT_CREATION_FEE + initialBuy}(
            "Init", "INI", "ipfs://init", bytes32("init"), 0, deadline
        );

        assertGt(MemeTokenV1(token).balanceOf(creator), 0);
    }

    function test_tradeFeeFormula_matchesOnePercent() public pure {
        uint256 ethIn = 1 ether;
        uint256 fee = (ethIn * TRADE_FEE_BPS) / EconomicsConstants.BASIS_POINTS;
        assertEq(fee, 0.01 ether);
    }
}
