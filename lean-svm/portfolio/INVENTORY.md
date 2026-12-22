# Loop inventory for Percolator

[Source tree](https://github.com/aeyakovenko/percolator-lean/tree/d0b39c8ac7a48785b199b035ffb547e222d28caa) · [Lean-SVM issue 188](https://github.com/aeyakovenko/lean-svm/issues/188)

The scan covers 57 implementation and entry modules. Of 49 reviewed candidates, 46 contain a direct self-reference and 39 of these return SolanaM. Each function has one primary category. Two implementations of the same operation count separately.

Start with `checkAllLegsFlatLoop` and `findMktInTrailLoop`. Both need bounds and a read-only frame. The first checks two fields in every record. The second must preserve the position of the first full entry with the requested key, even if a duplicate marker precedes it.

A generic sum must preserve overflow policy. A search that drops invalid rows would change the vault check, which rejects an invalid first match. Writes, paired cursors and arithmetic need separate handling.

## One list and one check, sum or first match (12)

Declaration | Input | Operation | Behavior to preserve
---|---|---|---
[findLegLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L170-L193) | Leg array | First | Active leg with the requested market ID. Return MAX_LEGS on a miss.
[findEmptySlotLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L196-L215) | Leg array | First | First inactive leg. Return MAX_LEGS on a miss.
[findMktInTrailLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L360-L374) | Trail | First | Skip duplicate markers, compare keys on full records and return zero on a miss.
[sumPortfolioMmLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L468-L495) | Leg array | Sum | Add cached maintenance margin for active non-flat legs. Propagate checkedAdd64 failure.
[checkAllLegsFlatLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L693-L714) | Leg array | All | Each leg must be inactive AND flat. The first failure returns nonzeroState.
[checkMarketAllowedLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matcher.lean#L133-L147) | Market ID prefix | First | Succeed on a match. Exhaustion returns marketNotAllowed.
[findPflLegSlotLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matchers/Impl/OracleAmmBase.lean#L153-L168) | Leg array | First | Find an active leg by market ID. Return MAX_LEGS on a miss.
[findAmmMarketSlotLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matchers/Impl/OracleAmmBase.lean#L171-L185) | Market ID prefix | First | Stop at count. The miss sentinel remains MAX_LEGS.
[checkNoDupMarketLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matchers/Impl/OracleAmmBase.lean#L216-L227) | Market ID prefix | All | Only entries before idx must differ from the candidate ID.
[checkPvMarketAllowedLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/PercolatorVault.lean#L400-L414) | Market ID prefix | First | Vault membership check. Exhaustion fails.
[pvLegRawByMid](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/PercolatorVault.lean#L432-L446) | Leg array | First | Read rawBasis from the first active match. Return zero on a miss.
[checkAmmNoCustomFeedLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/PercolatorVault.lean#L509-L526) | AMM slots | All | Check the feed type, confidence bound and age range on every configured slot.

## A dependent lookup or a nested check (8)

Declaration | Input | Operation | Behavior to preserve
---|---|---|---
[checkAllLegsFreshLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L395-L425) | Legs and markets | All | Check refresh and optional lock conditions. With a context, verify the market from the staged array or trail.
[sumPortfolioEqLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L501-L543) | Legs and markets | Sum | Resolve the market when positive PnL needs funding. Accumulate equity with satAdd64.
[hasUnderMmLegLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L548-L591) | Legs and markets | Any | Once the accumulator is set, subsequent iterations skip valuation.
[sumFundedPnlLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L614-L644) | Legs and markets | Sum | Skip the excluded market ID. Resolve positive PnL and saturate the sum.
[sumCorrGroupMmSideLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matchers/Impl/OracleAmmBase.lean#L189-L213) | AMM and portfolio | Sum | Skip the current slot. Resolve group peers in the portfolio and check the sum for the requested side.
[checkSubsetMarketsLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/PercolatorVault.lean#L416-L429) | Two ID prefixes | All | Each candidate ID must occur in the vault allowlist.
[verifyLegMarketEntryKLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/PercolatorVault.lean#L574-L625) | Trail and leg | First | Reject duplicate markers as visited. Validate the first key match and fail if missing or invalid.
[scanPvPflPosPnlLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/PercolatorVault.lean#L632-L662) | Legs and trail | Sum | Check the leg and its market before adding positive PnL with checked arithmetic.

## Indirect reads, instruction data or multiple cursors (6)

Declaration | Input | Operation | Behavior to preserve
---|---|---|---
[checkDistinctMarketIdDsl](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Impl/TradeMatcherDsl.lean#L177-L191) | Staged pointers | All | Dereference each earlier market and compare its ID to the candidate.
[findMktInArrLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L344-L358) | Staged pointers | First | Dereference pointers before comparing account keys. Return zero on a miss.
[checkDistinctMarketIdLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/TradeAndLiqOps.lean#L307-L321) | Staged pointers | All | Compare IDs only on the prefix of markets already visited.
[scanBatchNotionals](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matcher.lean#L224-L246) | Instruction bytes | Sum | Read capped offers from the instruction and maintain separate buy and sell notionals.
[pvSkipAccounts](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/PercolatorVault.lean#L684-L696) | Trail | Skip | Advance the cursor by a count without evaluating a predicate.
[pvDepositPairsLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/PercolatorVault.lean#L749-L765) | Two trails | Zip | Walk market and feed cursors in lockstep. Validate each aligned pair.

## Writes or stateful calls (13)

Declaration | Input | Operation | Behavior to preserve
---|---|---|---
[prepOffersLoopDsl](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Impl/TradeMatcherDsl.lean#L203-L256) | Trail and offers | Prepare | Stage market pointers and write the offer buffer.
[settleOffersLoopDsl](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Impl/TradeMatcherDsl.lean#L260-L295) | Staged offers | Settle | Build trade arguments and call tradeCore in sequence.
[zeroWordsLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L96-L111) | Words | Clear | Write zero to successive words.
[prepMatcherOffersLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/TradeAndLiqOps.lean#L327-L391) | Trail and offers | Prepare | Validate markets, stage pointers and write matcher input records.
[settleMatcherOffersLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/TradeAndLiqOps.lean#L394-L435) | Staged offers | Settle | Read the fill and execute a trade for each applicable offer.
[copyAllowedMarketsLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matcher.lean#L117-L131) | Market IDs | Copy | Check each ID and write it to the destination.
[quoteBatchOffersLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matcher.lean#L272-L312) | Batch offers | Quote | Write execution price and fill quantity for each offer.
[clearAllOrdersLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matchers/Impl/LimitMatcherBase.lean#L156-L169) | Order slots | Clear | Call clearOrderSlot on every slot.
[scanAndFillSlotLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matchers/Impl/LimitMatcherBase.lean#L337-L353) | Order slots | First | tryFillOrderSlot can change state before reporting a match.
[fillBatchOffersLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matchers/Impl/LimitMatcherBase.lean#L357-L376) | Offers and orders | Fill | Run a stateful slot scan for each offer in sequence.
[initAmmMarketsLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matchers/Impl/OracleAmmBase.lean#L262-L341) | Config and trail | Initialize | Read descriptors and trailing accounts, then populate AMM slots.
[copyPvMarketsLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/PercolatorVault.lean#L384-L398) | Market IDs | Copy | Check market IDs and copy them into vault storage.
[appendTrailReadonlyLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/PercolatorVault.lean#L890-L905) | Trail | Append | Write CPI metas and account info records for each trailing account.

## Models, generators and arithmetic (10)

Declaration | Input | Operation | Behavior to preserve
---|---|---|---
[zeroWordList](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Impl/SimpleOpsDsl.lean#L15-L17) | Word count | Generate | Build a list of writes for the DSL.
[checkLegsFlatQuery](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Impl/SimpleOpsDsl.lean#L56-L62) | Leg fields | All | Build a query from the last index down. The runtime loop walks forward.
[sumOpenCachedIm](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Impl/Withdraw.lean#L238-L242) | Decoded legs | Sum | Fold open legs using their cached initial margin as a natural number.
[sumOpenExpIm](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Impl/Withdraw.lean#L245-L249) | Legs and chain | Sum | Compute the expected initial margin from the account for each open leg.
[isAllowedMarketNat](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matcher.lean#L95-L96) | Market IDs | Any | Check membership in the decoded list.
[searchDiscount](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matcher.lean#L249-L258) | Bit positions | Search | Arithmetic search, independent of any account list.
[findPflLegIdxLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matchers/Impl/Common.lean#L251-L258) | Portfolio bytes | First | Search active market IDs in pure byte data. Return MAX_LEGS on a miss.
[zeroList](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Matchers/Impl/LimitMatcherDsl.lean#L48-L50) | Word count | Generate | Construct zeroing operations for a static layout.
[div128StepLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/OracleAdapter.lean#L233-L255) | Bit positions | Divide | Arithmetic iteration, independent of any account list.
[pow10Loop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/OracleAdapter.lean#L276-L288) | Exponent | Multiply | Compute a power of ten, independent of any account list.

## Scope and limits

The script reads Git blobs at the pinned revision. It includes Lean modules in Impl and top-level entry and helper modules under Percolator. It skips audit, ABI, proof and verification modules. See the path filter in inventory.py for the exact scope.

The candidate finder strips comments and strings, then looks for unqualified self-references and common iteration forms in top-level definitions. It can miss mutual recursion, qualified calls, local syntax, generated code and other combinators. The classifications are manual. The checks verify coverage of these candidates and the source links. They do not establish semantic equivalence, compute cost or coverage of every possible loop.
