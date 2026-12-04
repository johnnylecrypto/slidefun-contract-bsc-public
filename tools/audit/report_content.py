#!/usr/bin/env python3
"""Content for the SlideFun Protocol security audit report (round 2 - remediation review)."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from gen_audit_pdf import PDF, SEV, ACCENT, MUTED, INK  # noqa: E402

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("SlideFun-Security-Audit.pdf")

d = PDF()

# ============================================================== COVER
d.cover(
    "Security Audit Report",
    "SlideFun Bonding Curve Protocol - Robinhood Chain (4663) - Round 2, Remediation Review",
    [
        ("Scope", "src/ - 7 contracts, 4 libraries (1,444 LOC)"),
        ("Baseline", "2b877c4 plus the uncommitted remediation (9 src files)"),
        ("Toolchain", "Foundry / solc 0.8.24, via-ir, optimizer 200"),
        ("Dependencies", "OpenZeppelin Contracts 5.0.2"),
        ("Target", "Uniswap v3 (1% tier) on Robinhood Chain"),
        ("Date", "3 August 2026"),
    ],
    "NOT YET - BUT CLOSE. The critical defect is genuinely fixed, at the root rather than "
    "worked around. Two items still gate launch: one griefing vector can still stall migration, "
    "and the migration path has never once run against real Uniswap contracts.",
    SEV["HIGH"],
)

d.h2("Round 1 findings - remediation status")
d.table(
    ["Sev", "ID", "Finding", "Status"],
    [
        ["CRITICAL", "C-01", "migrate() always reverted: LP ratio mismatched the pool price by 5% against a 0.5% slippage guard", "Fixed - verified"],
        ["HIGH", "H-01", "createToken() reverted when the bundled initial buy exceeded curve capacity", "Fixed - verified"],
        ["HIGH", "H-02", "Migration griefable by pre-creating the pool at a wrong price", "Partly fixed - see H-03"],
        ["MEDIUM", "M-01", "No rescue path on BondingCurveV1: a stuck curve was unrecoverable", "Fixed - see M-04"],
        ["MEDIUM", "M-02", "DEV_ROLE could set tradeFeeBps to 99.99%, uncapped", "Fixed - capped at 10%"],
        ["MEDIUM", "M-03", "5% listing fee diverted value the pool never received as liquidity", "Fixed - now symmetric"],
        ["LOW", "L-01", "predictAddresses(address,bytes32) returned a wrong token address", "Fixed - overload removed"],
        ["LOW", "L-02", "Dust trades reverted with UnexpectedAmount or an arithmetic panic", "Fixed - TradeTooSmall"],
        ["LOW", "L-03", "Raw approve(); unused curveImplementation; ignored Create2 return", "Fixed"],
        ["INFO", "I-01", "CI never exercised the migration path", "Partly fixed - never green"],
    ],
    [0.10, 0.06, 0.63, 0.21],
)

d.h2("New findings in this round")
d.table(
    ["Sev", "ID", "Finding", "Status"],
    [
        ["HIGH", "H-03", "Seeded in-range liquidity at a wrong price still blocks migrate() indefinitely", "PoC confirmed"],
        ["HIGH", "I-02", "The migration path has still never executed against real Uniswap contracts", "Confirmed"],
        ["MEDIUM", "M-04", "rescueStuckEth sends all curve ETH to an admin-chosen address; refunds are off-chain", "Confirmed - accepted"],
        ["LOW", "L-04", "uniswapV3SwapCallback does not authenticate its caller", "Confirmed - benign today"],
        ["LOW", "L-05", "setGraduationEthThreshold has no bounds beyond non-zero", "Confirmed"],
        ["LOW", "L-06", "pools[token] is still written but never read; state.saleTokensRemaining is stale post-migration", "Confirmed - cosmetic"],
        ["INFO", "I-03", "Tokenomics changed: 10,000,000 tokens burned per graduation, LP depth 190M not 200M", "By design - document"],
        ["INFO", "I-04", "Breaking API changes for off-chain consumers (pool address, removed functions)", "By design - coordinate"],
    ],
    [0.10, 0.06, 0.63, 0.21],
)

d.para(
    "Severity combines impact and likelihood. CRITICAL = direct, unavoidable loss or lock-up of user "
    "funds on the happy path. HIGH = loss or denial of service reachable by any actor under realistic "
    "conditions. MEDIUM = conditional risk or centralisation exposure. LOW / INFO = correctness and "
    "hygiene issues with no direct fund impact.",
    size=8.6, color=MUTED,
)

# ============================================================== VERDICT
d._new_page()
d.h1("1. Verdict")
d.para(
    "The remediation is substantive work, not a patch over a symptom. C-01 was fixed at the root: the "
    "token side of the migration deposit is now scaled by exactly the same factor as the ETH side, so "
    "the deposited ratio matches the price the pool is initialised at by construction rather than by "
    "coincidence. Every round-one finding was addressed, each gained a test that would catch its "
    "regression, and the non-fork suite is now 75 tests, all passing.",
)
d.para("Two things still stand between this and a safe launch. Only one of them is a code change.")
d.bullets([
    "H-03: a griefer who seeds the pool with in-range liquidity at a wrong price still blocks "
    "migration. The price sweep added to fix H-02 deliberately gives up when the pool holds "
    "liquidity, and the readiness check then rejects the migration. This is no longer a permanent "
    "loss of funds - the new 30-day rescue bounds it - but the token never reaches the DEX on its "
    "intended path, and nothing forces the price back.",
    "I-02: the migration path has still never run against real Uniswap contracts. Both RPC endpoints "
    "are unreachable from this environment, so all five fork tests - including the only end-to-end "
    "migration test - could not execute, and both deployment manifests still record migrationTested: "
    "false. C-01 was precisely the class of bug that only a fork test catches. The fix is currently "
    "validated by arithmetic and by mocks that model none of Uniswap's amount accounting. The "
    "arithmetic is correct; that is not the same as having seen it work.",
])
d.para(
    "Recommendation: close H-03, then get one green fork run against Robinhood Chain before any "
    "mainnet deployment. Do not treat the new fork job's existence in CI as coverage until it has "
    "passed at least once. After that, a staged launch with a conservative graduation threshold for "
    "the first cohort is a reasonable next step.",
)

# ============================================================== SCOPE
d.h1("2. Scope and verification")

d.h2("2.1 What changed since round one")
d.para(
    "Nine source files were modified - BondingCurveV1, UniswapV3Migrator, PumpFactoryV1, "
    "ProtocolController, ProtocolErrors, IUniswapV3, Interfaces, BondingCurveMath and "
    "EconomicsConstants. Two new test suites were added (MigrationAccounting, StuckCurveRescue), "
    "four new fork tests were written for the migration griefing scenarios, and the round-one "
    "proof-of-concept tests in test/audit/ were rewritten to assert the fixed behaviour rather than "
    "the defect.",
)

d.h2("2.2 Verification performed")
d.bullets([
    "Line-by-line review of the full diff against the round-one baseline, plus a fresh read of each "
    "modified contract in full rather than reviewing the diff in isolation.",
    "Re-derivation of the migration ratio algebra from the curve invariant, to check that the C-01 "
    "fix holds for every graduation threshold rather than only the configured 3 ETH.",
    "Execution of the full non-fork suite: 15 suites, 75 tests, 0 failures.",
    "A new proof of concept (test/audit/GriefSeededLiquidityPoC.t.sol) isolating the migrator's "
    "control flow, covering the one griefing case the new fork tests do not.",
    "Review of the new fork tests and the new CI job, to determine what they would cover if run.",
])

d.h2("2.3 Verification NOT performed")
d.para(
    "The five fork tests could not execute: both rpc.mainnet.chain.robinhood.com and "
    "rpc.testnet.chain.robinhood.com were unreachable from this environment for the duration of the "
    "review. Nothing in this report constitutes evidence that migrate() succeeds against real "
    "Uniswap v3 contracts. The unit and integration suites cannot substitute for that: MockMigrator "
    "returns a hard-coded pool address and performs no Uniswap accounting whatsoever, which is "
    "exactly why it passed C-01 straight through in round one.",
)

# ============================================================== ROUND 1 FIXES
d._new_page()
d.h1("3. Round-one findings: verification of fixes")

d.finding_head("C-01", "CRITICAL", "Migration ratio mismatch - FIXED")
d.kv([
    ("Fix", "BondingCurveV1.sol:252-259"),
    ("Verified by", "test/audit/MigrationRatioPoC.t.sol, test/unit/MigrationAccounting.t.sol"),
    ("Residual", "None in the arithmetic. Unverified against real Uniswap - see I-02."),
])
d.para("The token side is now scaled by toDexLiquidityBps, matching the ETH side:")
d.code([
    "uint256 dexEth    = state.realEthReserve - listingFee;              // 95% of ETH",
    "uint256 dexTokens = (state.liquidityTokenReserve * toDexLiquidityBps)",
    "                    / EconomicsConstants.BASIS_POINTS;              // 95% of tokens",
], caption="BondingCurveV1.sol:252-259")
d.para(
    "This is correct for any threshold and any bps value, and the reason is worth stating precisely, "
    "because it is what makes the fix robust rather than merely tuned to the default. The pool is "
    "initialised at terminalSqrtPriceX96, which encodes 200,000,000 / grad tokens per ETH. The "
    "curve's ETH capacity is exactly grad: the invariant gives virtualEth = 4*grad/3 when the last "
    "sale token is sold, so realEth = 4*grad/3 - grad/3 = grad. The deposited ratio is therefore "
    "(200M * bps) / (grad * bps), and bps cancels. The supplied ratio equals the initialisation "
    "price identically, not approximately.",
)
d.code([
    "$ forge test --match-path test/audit/MigrationRatioPoC.t.sol -vv",
    "",
    "[PASS] test_C01_depositRatioMatchesInitialisationPrice()",
    "  pool ratio  tokens/ETH      66666666",
    "  supplied    tokens/ETH      66666666        <-- identical",
    "  consumed / desired  (bps)   9999            <-- was 9499, need >= 9950",
    "",
    "[PASS] test_C01_ratioHoldsAcrossThresholds()",
    "  grad   1 ETH -> 9999 bps     grad  10 ETH -> 9999 bps",
    "  grad   3 ETH -> 9999 bps     grad 100 ETH -> 9999 bps",
], caption="The round-one PoC, rewritten and re-run against the fixed code")
d.para(
    "The residual 1 bp is integer-division rounding on quantities of order 1e24 and is immaterial "
    "against the 50 bp tolerance. The excess tokens are burned rather than stranded, which is a "
    "deliberate consequence of this fix - see I-03.",
)

d.finding_head("H-01", "HIGH", "Initial-buy refund reverted - FIXED")
d.kv([
    ("Fix", "BondingCurveV1.sol:354-357"),
    ("Verified by", "test/audit/RefundPoC.t.sol"),
])
d.para(
    "The partial-fill refund in initialBuyFor now targets recipient - the creator - rather than "
    "msg.sender, which is the factory and has no receive(). The round-one boundary probe now "
    "succeeds across the whole range that previously reverted:",
)
d.code([
    "[PASS] test_H01_refundBoundaryNoLongerReverts()",
    "  initialBuy OK (wei) 3000000000000000000",
    "  initialBuy OK (wei) 3030000000000000000     <-- previously reverted",
    "  initialBuy OK (wei) 4000000000000000000     <-- previously reverted",
    "",
    "[PASS] test_H01_factoryCannotReceiveBareEth()   (the original cause, still true)",
], caption="Refund boundary after the fix")
d.para(
    "One consequence worth documenting: if a creator is itself a contract with no receive(), "
    "createToken with an oversized initial buy will revert on the refund. That is self-inflicted and "
    "acceptable, but integrators should know.",
)

d.finding_head("H-02", "HIGH", "Pool price griefing - PARTIALLY FIXED")
d.kv([
    ("Fix", "UniswapV3Migrator.sol:84-93, 163-179; PumpFactoryV1.sol:80-94"),
    ("Residual", "H-03 below - the case the fix does not reach"),
])
d.para(
    "The redesign is sound in its main line, and it addressed both halves of the original finding. "
    "Pool creation moved out of createToken and into migrateLiquidity, which removes the long window "
    "during which a pool sat empty and freely mispriceable; PumpFactoryV1 now passes address(0) as "
    "the pool at initialisation. Where a squatter has pre-created the pool anyway - the address is "
    "derived from the token pair, so anyone can - _forcePriceToExpected sweeps the price back with a "
    "1-wei swap, which costs nothing against a pool with no liquidity, and uniswapV3SwapCallback "
    "refuses to pay any non-zero debt. Separately, the old PoolNotEmpty guard was correctly "
    "identified as a denial of service in its own right and replaced with a price-only check, since "
    "mint() derives the amounts it takes from the current price and tick range alone.",
)
d.para(
    "What the fix does not cover is the pool that is mispriced and holds liquidity in range at the "
    "same time. That is H-03.",
)

d.finding_head("M-01", "MEDIUM", "No rescue path - FIXED")
d.kv([
    ("Fix", "BondingCurveV1.sol:365-384 (rescueStuckEth)"),
    ("Verified by", "test/unit/StuckCurveRescue.t.sol - 9 tests"),
    ("Residual", "M-04 - the rescue is centralised"),
])
d.para(
    "rescueStuckEth is correctly gated on every axis: GraduationPending only, 30 days after "
    "graduation, DEFAULT_ADMIN_ROLE only, non-zero recipient, nonReentrant, state written before the "
    "transfer, and one-way into a new Rescued status that permanently closes migrate(). That last "
    "point is the right call - once the ETH has left, the deposit ratio can no longer match the pool "
    "price, so a later migration would be unsound. The delay is load-bearing: migration is "
    "permissionless and completes in one transaction, so a healthy curve is always migrated long "
    "before the window opens and rescue can never front-run one. The tests cover each gate, including "
    "the negative cases and the DEV_ROLE-is-not-enough case.",
)

d.finding_head("M-02", "MEDIUM", "Uncapped trade fee - FIXED")
d.para(
    "MAX_TRADE_FEE_BPS = 1000 caps the fee at 10%, ten times the 100 bps default, enforced in "
    "setTradeFeeBps. Worth noting that each curve freezes tradeFeeBps at initialisation, so a fee "
    "change only affects tokens created afterwards - existing curves are untouched. That is the safer "
    "of the two possible designs. The timelock half of the round-one finding was not implemented, so "
    "a compromised DEV_ROLE key can still move the fee to the ceiling instantly for new tokens. "
    "Acceptable for launch given the cap, but TradeFeeBpsUpdated should be alerted on.",
)

d.finding_head("M-03", "MEDIUM", "Listing fee asymmetry - FIXED")
d.para(
    "The 5% ETH skim is now matched by a 5% reduction on the token side, so the fee no longer "
    "distorts the deposited ratio. The withheld tokens are burned rather than retained by the "
    "protocol. This is the same change as C-01 viewed from the economic side; the resulting supply "
    "change is I-03.",
)

d.h2("Low-severity fixes")
d.bullets([
    "L-01: the two-argument predictAddresses overload was removed entirely along with its "
    "placeholder metadata, and createToken no longer predicts at all - it uses the addresses "
    "returned by the two Create2.deploy calls, so no second derivation exists that could drift from "
    "what was deployed. Breaking change for any caller of the old overload.",
    "L-02: dust trades now revert with an explicit TradeTooSmall on both sides. The buy guard is "
    "exact rather than a magic constant - ethIn * feeBps < BASIS_POINTS is precisely the condition "
    "under which the fee rounds to zero. The sell guard replaces an arithmetic panic. Note that the "
    "quote view functions now revert rather than returning zero for dust inputs, which front-ends "
    "must handle.",
    "L-03: forceApprove replaces raw approve in both contracts; the unused curveImplementation field "
    "and the full BondingCurveV1 deployment in the factory constructor were removed; the "
    "Create2.deploy return value is now used directly; the no-op expression statements are gone.",
])

# ============================================================== NEW FINDINGS
d._new_page()
d.h1("4. New findings")

d.finding_head("H-03", "HIGH", "Seeded in-range liquidity at a wrong price still blocks migration")
d.kv([
    ("Contract", "UniswapV3Migrator.sol:166-173"),
    ("Impact", "Migration blocked indefinitely; ETH recoverable only via the 30-day rescue"),
    ("Likelihood", "Medium - cheap to execute, requires intent"),
    ("Status", "Reproduced: test/audit/GriefSeededLiquidityPoC.t.sol"),
])
d.para(
    "_forcePriceToExpected returns early, without correcting the price, whenever the pool reports "
    "non-zero liquidity. _assertPoolReadyForMigration then rejects the migration:",
)
d.code([
    "function _forcePriceToExpected(address pool, uint160 expectedSqrtPriceX96) internal {",
    "    (uint160 currentSqrtPriceX96,,,,,,) = IUniswapV3Pool(pool).slot0();",
    "    if (_withinPriceTolerance(currentSqrtPriceX96, expectedSqrtPriceX96)) return;",
    "    if (IUniswapV3Pool(pool).liquidity() != 0) return;   // <-- gives up silently",
    "",
    "    IUniswapV3Pool(pool)",
    "        .swap(address(this), currentSqrtPriceX96 > expectedSqrtPriceX96, 1, expectedSqrtPriceX96, \"\");",
    "}",
], caption="UniswapV3Migrator.sol:166-173")
d.para(
    "IUniswapV3Pool.liquidity() reports only the liquidity in range at the current tick. An attacker "
    "therefore creates the pool at a wrong price and mints a narrow position straddling that price. "
    "liquidity() is non-zero, the sweep gives up, and the readiness check reverts with "
    "PoolPriceMismatch on every subsequent migrate() call. The meme tokens for the position are "
    "bought from the curve itself and the position can be dust.",
)
d.para(
    "Critically, there is no economic force that restores the price. A pre-migration meme token has "
    "no market outside its own curve, and the curve does not arbitrage against the v3 pool, so the "
    "wrong price persists until someone chooses to correct it at their own cost. The round-one "
    "remediation notes argue that a griefer's mispriced liquidity is self-correcting because anyone "
    "may arbitrage it - that reasoning holds for a token with an external market, but not for one "
    "whose only price source is the curve it has not yet left.",
)
d.code([
    "$ forge test --match-path test/audit/GriefSeededLiquidityPoC.t.sol -vv",
    "",
    "[PASS] test_H02residual_seededLiquidityAtWrongPriceBlocksMigration()",
    "  pool price before    39614081257132168796771975168",
    "  expected price       79228162514264337593543950336",
    "  pool liquidity       1000",
    "  pool price after     39614081257132168796771975168   <-- sweep skipped",
    "  -> migrateLiquidity reverts PoolPriceMismatch",
    "",
    "[PASS] test_H02residual_control_emptyPoolReachesTheSweep()",
    "  swept price          79228162514264337593543950336   <-- empty pool works",
], caption="Reproduction - the control isolates liquidity() != 0 as the sole blocker")
d.para(
    "The mocks here stand in for Uniswap only to make the migrator's control flow observable. The "
    "claim under test is which branch is taken inside UniswapV3Migrator, not Uniswap's own "
    "behaviour; the end-to-end empty-pool case is covered on a fork by "
    "test_fork_migrationSurvivesPreCreatedMispricedPool.",
)
d.para(
    "Severity is HIGH rather than CRITICAL because rescueStuckEth bounds the outcome: after 30 days "
    "the ETH can be returned. But the token never reaches the DEX, which is the protocol's central "
    "promise, and the refund path is off-chain and discretionary - see M-04.",
)
d.para(
    "Suggested direction: rather than giving up when liquidity is present, either mint against the "
    "pool at whatever price it is at provided that price is within a wider band, letting amount0Min "
    "and amount1Min protect the deposit; or allow the migrator to swap through pre-existing "
    "liquidity up to a bounded cost instead of refusing to pay anything. Either way the decision "
    "should be explicit rather than an early return, and tested on a fork. At minimum, revert with a "
    "distinct error here so the condition is diagnosable on-chain instead of surfacing as a generic "
    "price mismatch.",
)

d.finding_head("I-02", "HIGH", "The migration path has never run against real Uniswap contracts")
d.kv([
    ("Evidence", "5 fork tests unexecutable; deployments/4663.json and 46630.json: migrationTested false"),
    ("Impact", "The primary fix is unvalidated against the system it must work with"),
])
d.para(
    "This is a process finding rather than a code defect, and it is the single largest remaining "
    "risk. C-01 was a bug that every unit and integration test passed straight through, because "
    "MockMigrator returns a hard-coded pool address and models none of Uniswap's amount accounting. "
    "The fix for C-01 is now validated by that same class of test, plus arithmetic. The arithmetic is "
    "sound - but the failure mode being guarded against is precisely an incorrect model of how the "
    "position manager consumes amounts, which is the one thing a mock cannot tell you.",
)
d.para(
    "The new CI job is correctly structured: the main job excludes test/fork, and a separate fork job "
    "runs the migration suite against a pinned block with the RPC URL supplied as a secret. It has "
    "never produced a green run. Treat the following as the launch gate:",
)
d.bullets([
    "test_fork_fullMigrationFlow passes against Robinhood Chain.",
    "The three pre-created-pool griefing fork tests pass.",
    "A fork test is added for H-03, whichever way that finding is resolved.",
    "Both deployment manifests are updated to migrationTested: true from a real run, not by hand.",
])

d.finding_head("M-04", "MEDIUM", "Rescue centralisation: funds go to an admin-chosen address")
d.kv([
    ("Contract", "BondingCurveV1.sol:365-384"),
    ("Impact", "Holders depend on an off-chain, discretionary refund"),
])
d.para(
    "rescueStuckEth sends the entire realEthReserve to a recipient chosen by the admin. There is no "
    "on-chain pro-rata claim: holders keep tokens that are, at that point, unsellable, since Rescued "
    "blocks both trading and migration. The 30-day delay and the admin-only gate are correct as far "
    "as they go, and the team accepted this centralisation knowingly in exchange for a simpler "
    "implementation than on-chain redemption. Two consequences follow: the admin key must be a "
    "multisig, because it can drain any curve stuck for 30 days; and the refund is an off-chain "
    "obligation with no on-chain guarantee, so the process for honouring it should be written down "
    "before launch, not after the first stuck curve.",
)
d.para(
    "This compounds with H-03. The same party who can grief a pool could also, 30 days later, be the "
    "beneficiary of the rescue. That path is slow, admin-gated and publicly visible, and there is no "
    "suggestion it is intended - but it should not be reachable by design. A per-holder pro-rata "
    "claim against the rescued balance would remove the trust assumption entirely.",
)

d.h2("Low severity and informational")
d.bullets([
    "L-04: uniswapV3SwapCallback is external with no check that the caller is the expected pool. It "
    "is pure and only ever reverts, so it is not exploitable today - but it is one refactor away from "
    "being a real hole, and the comment above it already documents an assumption the code does not "
    "enforce. Add the pool check now while it is free.",
    "L-05: setGraduationEthThreshold rejects only zero. Very small values produce a degenerate curve, "
    "since ethOffset = grad / 3 rounds to zero below 3 wei. Reachable only by DEV_ROLE "
    "misconfiguration, but sane bounds cost nothing.",
    "L-06: migrateLiquidity still writes pools[token], but the mapping is no longer read anywhere now "
    "that the pool is resolved from the v3 factory on each call - a dead storage write on the "
    "protocol's most gas-heavy path. Separately, state.saleTokensRemaining retains its pre-migration "
    "value after migrate() even though those tokens have been burned; harmless, since Migrated blocks "
    "all trading, but misleading to off-chain readers of getState().",
    "I-03: tokenomics changed as a direct consequence of the C-01 fix. 5% of the liquidity allocation "
    "- 10,000,000 tokens - is now burned at every graduation, so post-migration supply is about 990M "
    "rather than 1B, and delivered LP depth is 190M rather than the 200M the documentation states. "
    "This is the correct fix, but it is a user-visible change that should be documented before launch.",
    "I-04: breaking changes for off-chain consumers. TokenCreated now emits address(0) as the pool, "
    "since the pool does not exist until migration; BondingCurveV1.pool() returns address(0) until "
    "then; initializePoolForToken and the two-argument predictAddresses were removed; the quote views "
    "now revert on dust. Indexers, the backend and the admin front-end all need coordinated updates.",
])

# ============================================================== POSITIVES
d._new_page()
d.h1("5. What the codebase does well")
d.bullets([
    "The remediation itself was done properly: each fix addresses the cause rather than the symptom, "
    "and each arrived with a test that would catch its regression. The two new suites - "
    "MigrationAccounting and StuckCurveRescue - test the properties that actually matter (the "
    "deposited ratio equals the terminal price; rescue cannot front-run a healthy migration) rather "
    "than merely exercising the new code paths.",
    "The team correctly identified that its own round-one mitigation, the PoolNotEmpty guard, was "
    "itself a denial of service, and reasoned from first principles about what mint() actually needs "
    "from the pool. That is the right instinct.",
    "Reentrancy is handled consistently: nonReentrant on every state-changing external entry point, "
    "with state written before external calls throughout, including in the new rescue path.",
    "The curve is solvency-checked on the sell path - realEthReserve is verified to cover ethOut plus "
    "fee before any transfer, so the curve cannot be drained below its own accounting.",
    "Accounting lives in explicit reserve variables rather than being inferred from "
    "address(this).balance, so a forced ETH donation cannot inflate reserves. This is directly tested.",
    "Round-trip trades are provably unprofitable, and the invariant suite confirms the sale "
    "allocation is never exceeded across 2,048 randomised calls.",
    "Custom errors throughout, and the suite now spans unit, integration, differential, invariant, "
    "fuzz and fork styles across 75 non-fork tests - a stronger baseline than is typical at this "
    "stage, and materially stronger than at round one.",
])

d.h1("6. Launch checklist")
d.para("In order. The first two are blocking.")
d.table(
    ["#", "Action", "Blocking"],
    [
        ["1", "Get one green fork run against Robinhood Chain; update both deployment manifests to migrationTested: true from that run (I-02)", "Yes"],
        ["2", "Resolve H-03 and add a fork test for a mispriced pool holding in-range liquidity", "Yes"],
        ["3", "Authenticate the caller in uniswapV3SwapCallback (L-04)", "Recommended"],
        ["4", "Document the 10,000,000-per-graduation burn and the 190M LP depth (I-03)", "Recommended"],
        ["5", "Coordinate the breaking API changes with backend, indexer and admin front-end (I-04)", "Recommended"],
        ["6", "Write down the rescue refund process, or implement pro-rata claims (M-04)", "Recommended"],
        ["7", "Confirm the admin key is a multisig before the first mainnet deployment (M-04)", "Recommended"],
        ["8", "Bounds on setGraduationEthThreshold; drop the dead pools[] write (L-05, L-06)", "Optional"],
        ["9", "Alert on TradeFeeBpsUpdated; consider a timelock on the fee setters (M-02 residual)", "Optional"],
        ["10", "Stage the launch: conservative graduation threshold for the first cohort", "Advisory"],
    ],
    [0.05, 0.78, 0.17],
)

d.h1("7. Conclusion")
d.para(
    "The engineering response to round one was strong. C-01 - which bricked every graduation and "
    "locked all curve ETH - is fixed at the root, and correctly for every configuration rather than "
    "tuned to the default. H-01 is fixed. The rescue mechanism, the fee cap and the dust-trade guards "
    "are all well judged, and the team's second pass on its own H-02 mitigation showed real care. "
    "Where the remediation fell short, it fell short narrowly: H-03 is a case the team clearly "
    "considered, since three fork tests were written for adjacent scenarios, and the fix should be "
    "small.",
)
d.para(
    "What has not changed since round one is that nobody has yet watched this protocol migrate a "
    "token on a real chain. Every conclusion in this report about the migration path rests on reading "
    "code and doing arithmetic, because the fork tests still cannot run here. That is the "
    "recommendation this review ends on: not more analysis, but one green fork run.",
)
d.hrule()
d.para(
    "This review covers the source at commit 2b877c4 plus the uncommitted remediation to nine files "
    "in src/. It makes no assurance about deployed bytecode, key management, the admin front-end, or "
    "the economic design of the curve. Fork-dependent behaviour was not verified: both Robinhood RPC "
    "endpoints were unreachable throughout. A security review reduces risk; it does not eliminate it. "
    "The nine proof-of-concept tests referenced throughout are in test/audit/ so that every finding "
    "can be independently reproduced and each fix verified.",
    size=8.4, color=MUTED,
)

d.finish(OUT, "SlideFun Protocol - Security Audit Report (Round 2)")
print("wrote %s" % OUT)
