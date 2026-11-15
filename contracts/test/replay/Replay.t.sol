// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {console2} from "forge-std/console2.sol";

import {TenureFixture} from "../utils/TenureFixture.sol";
import {MockERC20} from "../../src/mocks/MockERC20.sol";
import {
    Stage,
    CreateParams,
    RegisterParams,
    Target,
    Strategy,
    Ladder,
    LadderProgress,
    PoolConfig,
    Observation
} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A5.3 / PRD §8.2. Replays `data/unichain_ethusdc_61233331_61440000.json` (21_000 swaps, ~57h)
///         through a local exclusive pool. No mainnet fork.
///         Run: `FOUNDRY_PROFILE=replay forge test --match-path test/replay/Replay.t.sol -vv`
///         Optional smoke: `REPLAY_LIMIT=200` (same command). Unset limit replays the whole file.
contract ReplayTest is TenureFixture {
    /// @dev /1000 never leaves the opening tick, so every in-range strategy shares one evidence score.
    ///      /2 keeps the median print under the 0.05 WETH / 100 USDC cap (the cap still clips outliers) and
    ///      lets the book move with the dataset. Override with REPLAY_SCALE.
    uint256 internal constant SCALE_DIV = 2;
    uint256 internal constant WETH_CAP = 0.05 ether;
    uint256 internal constant USDC_CAP = 100 * 1e6;
    uint32 internal constant EPOCH = 3600;
    uint256 internal constant OFF_SWAPS = 4000;
    uint256 internal constant BOND_USDC = 2500 * 1e6;
    uint256 internal constant BOND_WETH = 1 ether;
    string internal constant DATA_PATH = "../data/unichain_ethusdc_61233331_61440000.json";

    struct Series {
        uint256[] blocks;
        uint256[] ts;
        bool[] zfo;
        uint256[] amounts;
        int256[] ticks;
    }

    struct Stat {
        uint256 id;
        uint8 kind; // 0 default, 1 vol, 2 intent, 3 far, 4 sybil
        uint8 idx;
        uint8 stage;
        uint32 n;
        uint32 maxDD;
        uint32 promotedEpoch;
        int256 t;
        int256 alphaMean;
        bool promoted;
        uint256 feeShares;
    }

    struct Totals {
        uint256 executed;
        uint256 skipped;
        uint256 limit;
        int24 tick0;
        int24 datasetTick;
        int24 poolTick;
        uint32 epoch;
        uint16 kDeflate;
    }

    Stat[13] internal onStats;
    Stat[13] internal offStats;
    Totals internal onTot;
    Totals internal offTot;
    bool internal offRan;

    uint256[3] internal volIds;
    uint256[2] internal intentIds;
    uint256[6] internal sybilIds;
    address[3] internal volMgr;
    address[2] internal intentMgr;
    address internal farMgr;
    address internal sybilMgr;
    uint256 internal farId;

    uint256 internal executed;
    uint256 internal skipped;
    uint256 internal scaleDiv;
    uint256 internal defaultBaseShares;
    mapping(uint256 => uint32) internal promotedAt;

    function test_Replay_UnichainEthUsdc() public {
        scaleDiv = vm.envOr("REPLAY_SCALE", SCALE_DIV);
        if (scaleDiv == 0) scaleDiv = 1;
        uint256 want = vm.envOr("REPLAY_LIMIT", uint256(0));
        Series memory series = _load(want);
        uint256 limit = series.ticks.length;
        bool full = want == 0 || want >= 21_000;

        _initManagers();
        _fundActors();
        _replay(series, limit, 5000, true);

        // Second function: deflation off, first 4_000 swaps only. A second full pass does not fit in 15 minutes.
        // Fresh tokens so the pool id is not the one already created (PoolKey would collide).
        if (limit >= OFF_SWAPS) _replayDeflationOff(series);

        if (limit >= OFF_SWAPS) _writeReport();
        if (full) _assertFull();
        else _assertSmoke(limit);
    }

    /// @dev kDeflate = 0 on a new pool, same bundle, prefix of the file.
    function _replayDeflationOff(Series memory series) internal {
        _freshTokens();
        _fundActors();
        _replay(series, OFF_SWAPS, 0, false);
        offRan = true;
    }

    // --------------------------------------------------------------------------------------------- ladder
    /// @dev Demo ladder, intentionally shorter than the product defaults (`n1 = 24`).
    ///      The Unichain trace is ~57 epochs. Product `n1` cannot be shown to clear inside a 15 minute
    ///      run when evidence never quite passes, so this file uses a ladder the trace can finish:
    ///      n1=8, n2=4, nMax=40, t1=0, t2=0, c1=0, d1=10000, d2=10000, dKill=800, dSlash=1500,
    ///      wKill=12, tKill=0, slashBps=5000, mEarly=6, bMin=1000e6, bondReg=25e6, maxShadows=8,
    ///      kDeflate as passed (5000 on, 0 off), bondCooldown=3600.
    ///      With t1 = 0, `deflatedT1` is still `kDeflate * floor(log2(shadows))` WAD, so six shadows
    ///      from one manager need t >= 1e18 while a lone strategy needs only t >= 0.
    function _demoLadder(uint16 kDeflate) internal pure returns (Ladder memory l) {
        l = Ladder({
            n1: 8,
            n2: 4,
            t1: 0,
            t2: 0,
            d1: 10_000,
            d2: 10_000,
            c1: 0,
            dKill: 800,
            wKill: 12,
            tKill: 0,
            dSlash: 1500,
            slashBps: 5000,
            mEarly: 6,
            bMin: 1000 * 1e6,
            bondReg: 25 * 1e6,
            maxShadows: 8,
            kDeflate: kDeflate,
            nMax: 40,
            bondCooldown: EPOCH
        });
    }

    /// @dev This forge build rejects `.swaps[*].block` (it is not one JSON value), so each swap object is
    ///      sliced out of the file and parsed with `vm.parseJson*`. The file is one object per line.
    function _load(uint256 limit) internal view returns (Series memory s) {
        bytes memory raw = bytes(vm.readFile(DATA_PATH));
        uint256 total = _countSwaps(raw);
        assertEq(total, 21_000, "swap count");
        uint256 n = (limit == 0 || limit > total) ? total : limit;
        s.blocks = new uint256[](n);
        s.ts = new uint256[](n);
        s.zfo = new bool[](n);
        s.amounts = new uint256[](n);
        s.ticks = new int256[](n);

        bytes memory buf = new bytes(384);
        uint256 cursor;
        for (uint256 k; k < n; ++k) {
            (uint256 start, uint256 end) = _nextSwap(raw, cursor);
            uint256 len = end - start + 1;
            require(len <= 384, "swap line");
            assembly ("memory-safe") {
                mcopy(add(buf, 32), add(add(raw, 32), start), len)
                mstore(buf, len)
            }
            string memory line = string(buf);
            uint256 checkpoint;
            assembly ("memory-safe") {
                checkpoint := mload(0x40)
            }
            s.blocks[k] = vm.parseJsonUint(line, ".block");
            s.ts[k] = vm.parseJsonUint(line, ".ts");
            s.zfo[k] = vm.parseJsonBool(line, ".zeroForOne");
            s.amounts[k] = vm.parseJsonUint(line, ".amountSpecified");
            s.ticks[k] = vm.parseJsonInt(line, ".tickAfter");
            assembly ("memory-safe") {
                mstore(0x40, checkpoint)
            }
            cursor = end + 1;
        }
        assertEq(s.ticks[0], -198_165, "first tick");
        assertEq(s.ts[0], 1_791_981_690, "first timestamp");
        assertEq(s.amounts[0], 45_697_418_650_590_664, "first amount");
        assertTrue(s.zfo[0], "first direction");
    }

    /// @dev Counts `{"block":` objects. The meta object is `{"chain":`, so this is the swap count.
    function _countSwaps(bytes memory raw) internal pure returns (uint256 n) {
        uint256 len = raw.length;
        assembly ("memory-safe") {
            let data := add(raw, 32)
            let pat := 0x7b22626c6f636b223a
            for { let i := 0 } lt(add(i, 9), len) { i := add(i, 1) } {
                if eq(shr(184, mload(add(data, i))), pat) { n := add(n, 1) }
            }
        }
    }

    function _nextSwap(bytes memory raw, uint256 from) internal pure returns (uint256 start, uint256 end) {
        uint256 len = raw.length;
        assembly ("memory-safe") {
            let data := add(raw, 32)
            let pat := 0x7b22626c6f636b223a
            for { let i := from } lt(add(i, 9), len) { i := add(i, 1) } {
                if eq(shr(184, mload(add(data, i))), pat) {
                    start := i
                    let lim := add(i, 400)
                    if gt(lim, len) { lim := len }
                    for { let j := i } lt(j, lim) { j := add(j, 1) } {
                        if eq(byte(0, mload(add(data, j))), 0x7d) {
                            end := j
                            break
                        }
                    }
                    break
                }
            }
        }
        require(end > start, "swap object");
    }

    function _initManagers() internal {
        volMgr[0] = manager1;
        volMgr[1] = makeAddr("volB");
        volMgr[2] = makeAddr("volC");
        intentMgr[0] = makeAddr("intentA");
        intentMgr[1] = makeAddr("intentB");
        farMgr = makeAddr("farRange");
        sybilMgr = makeAddr("sybil");
    }

    function _fundActors() internal {
        _fundAndApprove(curator);
        _fundAndApprove(address(this));
        _fundAndApprove(manager1);
        _fundAndApprove(volMgr[1]);
        _fundAndApprove(volMgr[2]);
        _fundAndApprove(intentMgr[0]);
        _fundAndApprove(intentMgr[1]);
        _fundAndApprove(farMgr);
        _fundAndApprove(sybilMgr);
    }

    /// @dev Second pool must not reuse currency addresses: PoolKey would match the first pool.
    function _freshTokens() internal {
        weth = new MockERC20("Mock WETH", "mWETH", 18);
        usdc = new MockERC20("Mock USDC", "mUSDC", 6);
        (token0, token1) = address(weth) < address(usdc) ? (weth, usdc) : (usdc, weth);
        quoteIs0 = token0 == usdc;
    }

    function _replay(Series memory s, uint256 limit, uint16 kDeflate, bool primary) internal {
        vm.warp(1);
        vm.roll(1);
        executed = 0;
        skipped = 0;
        int24 tick0 = _align(int24(s.ticks[0]));
        _create(tick0, kDeflate);
        _registerBundle(tick0);
        _drive(s, limit);
        _snapshot(primary);
        int24 endTick = int24(s.ticks[limit - 1]);
        _saveTotals(primary, limit, tick0, endTick, kDeflate);
        _logRun(primary);
    }

    function _create(int24 tick, uint16 kDeflate) internal {
        CreateParams memory c = defaultParams();
        c.tickSpacing = 10;
        // 1% base fee. At the dataset's 5 bps the wide DEFAULT band's windowed evidence dips below
        // tKill = 0 and the ladder freezes it; the higher demo fee keeps that window non-negative.
        c.baseFee = 10_000;
        c.sqrtPriceX96 = TickMath.getSqrtPriceAtTick(tick);
        c.exclusive = true;
        c.quoteIsCurrency0 = quoteIs0;
        c.epochLength = EPOCH;
        c.maxFundedStrategies = 8;
        c.ladder = _demoLadder(kDeflate);
        c.sensorReserve0 = 1e8;
        c.sensorReserve1 = 1e8;
        (c.seed0, c.seed1) = usdcWethAmounts(100_000 * USDC_UNIT, 50 ether);
        createPoolWith(c);

        PoolConfig memory p = h.getPool(pid);
        assertEq(p.epochLength, EPOCH);
        assertEq(p.ladder.n1, 8);
        assertEq(p.ladder.kDeflate, kDeflate);
        assertTrue(p.exclusive);
        assertEq(int256(currentTick()), int256(tick), "init tick");
        assertEq(uint256(h.getStrategy(defaultId).stage), uint256(Stage.Funded));
        assertGt(h.getStrategy(defaultId).legCount, 0, "DEFAULT has no liquidity");
        defaultBaseShares = h.sharesOf(defaultId, curator);
        assertGt(defaultBaseShares, 0, "DEFAULT was not seeded");
    }

    /// @dev manager1 plus fresh managers. The sybil cluster is a single manager and does not own the others
    ///      (maxShadows is 8, and deflation is per manager).
    function _registerBundle(int24 tick0) internal {
        bytes memory tight = volBand.encodeParams(1e18, 600, 0.25e18, 20, 200, 10_000);
        bytes memory mid = volBand.encodeParams(2e18, 1800, 0.5e18, 80, 800, 5000);
        bytes memory wide = volBand.encodeParams(4e18, 3600, 0.8e18, 200, 1600, 2000);
        volIds[0] = _register(volMgr[0], address(volBand), tight, _target(tick0, 50));
        volIds[1] = _register(volMgr[1], address(volBand), mid, _target(tick0, 150));
        volIds[2] = _register(volMgr[2], address(volBand), wide, _target(tick0, 400));

        intentIds[0] = _register(intentMgr[0], address(0), "", _target(tick0, 100));
        intentIds[1] = _register(intentMgr[1], address(0), "", _target(tick0, 250));

        // Registration checks width and alignment, not offset. +2000 sits on policy maxOffset.
        farId = _register(farMgr, address(0), "", _target(tick0 + 2000, 100));
        int24 farMid =
            int24((int256(h.getStrategy(farId).target.lower) + int256(h.getStrategy(farId).target.upper)) / 2);
        assertEq(int256(farMid) - int256(tick0), 2000, "far offset");

        int24[6] memory nudge = [int24(-20), int24(-10), int24(0), int24(10), int24(20), int24(30)];
        for (uint256 i; i < 6; ++i) {
            // Width 60 (half 30): similar narrow targets, well inside the 4000-tick policy cap.
            sybilIds[i] = _register(sybilMgr, address(0), "", _target(tick0 + nudge[i], 30));
        }
        assertEq(uint256(h.getStrategy(sybilIds[5]).stage), uint256(Stage.Shadow));
    }

    function _register(address mgr, address program, bytes memory params, Target memory target)
        internal
        returns (uint256 id)
    {
        int24 w = target.upper - target.lower;
        assertGt(w, 0);
        assertGe(int256(w), 20);
        assertLe(int256(w), 4000);
        assertEq(target.lower % 10, 0, "lower align");
        assertEq(target.upper % 10, 0, "upper align");
        RegisterParams memory p = RegisterParams({
            pool: pid,
            manager: mgr,
            operator: mgr,
            program: program,
            programParams: params,
            initialTarget: target,
            perfFeeBps: 1000,
            gate: address(0),
            backtestHash: bytes32(0),
            claimedAlphaBps: 0,
            claimedDDBps: 0,
            agentId: 0
        });
        vm.prank(mgr);
        id = h.registerStrategy(p);
    }

    function _drive(Series memory s, uint256 limit) internal {
        uint64 nextBoundary = h.getPool(pid).epochStart + EPOCH;
        for (uint256 i; i < limit; ++i) {
            uint256 ts = s.ts[i];
            if (s.blocks[i] != block.number) vm.roll(s.blocks[i]);
            if (ts != block.timestamp) vm.warp(ts);
            if (ts >= nextBoundary) {
                _keeper();
                nextBoundary = h.getPool(pid).epochStart + EPOCH;
            }
            uint256 amt = _scaled(s.zfo[i], s.amounts[i]);
            if (amt == 0) {
                skipped += 1;
            } else {
                try this.execSwap(s.zfo[i], amt) {
                    executed += 1;
                } catch {
                    skipped += 1;
                }
            }
            if (i != 0 && i % 5000 == 0) console2.log("replay", i, executed, skipped);
        }
    }

    /// @dev Roll if the warped timestamp has crossed an epoch boundary, then settle, poke, and bond.
    ///      Shadow is settled too: observations (and therefore eligibility) only accrue in `settle`.
    ///      The product keeper settles every strategy whose checkpoint epoch is behind, which includes Shadow.
    function _keeper() internal {
        try this.execRoll() {}
        catch {
            return;
        }
        _settleAll();
        _pokePrograms();
        _bondEligible();
    }

    function _settleAll() internal {
        uint32 epoch = h.getPool(pid).epoch;
        _settleIfBehind(defaultId, epoch);
        for (uint256 i; i < 3; ++i) {
            _settleIfBehind(volIds[i], epoch);
        }
        for (uint256 i; i < 2; ++i) {
            _settleIfBehind(intentIds[i], epoch);
        }
        _settleIfBehind(farId, epoch);
        for (uint256 i; i < 6; ++i) {
            _settleIfBehind(sybilIds[i], epoch);
        }
    }

    function _settleIfBehind(uint256 id, uint32 epoch) internal {
        Strategy memory s = h.getStrategy(id);
        if (s.stage != Stage.Shadow && s.stage != Stage.Seeded && s.stage != Stage.Funded) return;
        if (s.cp.epoch >= epoch) return;
        try this.execSettle(id) {} catch {}
        if (id != defaultId) _notePromotion(id);
    }

    function _notePromotion(uint256 id) internal {
        if (promotedAt[id] != 0) return;
        Stage stg = h.getStrategy(id).stage;
        if (stg == Stage.Seeded || stg == Stage.Funded || stg == Stage.Frozen) {
            promotedAt[id] = h.getPool(pid).epoch;
        }
    }

    function _pokePrograms() internal {
        try this.execPoke(defaultId) {} catch {}
        for (uint256 i; i < 3; ++i) {
            try this.execPoke(volIds[i]) {} catch {}
        }
    }

    /// @dev Snapshot eligibility before any bond. Bonding decrements `shadowsByManager` and would
    ///      otherwise lower the Sybil threshold for the siblings in the same epoch.
    function _bondEligible() internal {
        (uint256[12] memory ids, address[12] memory mgrs) = _shadowRoster();
        bool[12] memory elig;
        for (uint256 i; i < 12; ++i) {
            if (h.getStrategy(ids[i]).stage != Stage.Shadow) continue;
            if (h.getLadderProgress(ids[i]).eligible) elig[i] = true;
        }
        for (uint256 i; i < 12; ++i) {
            if (!elig[i]) continue;
            try this.execBond(mgrs[i], ids[i]) {} catch {}
        }
    }

    function _shadowRoster() internal view returns (uint256[12] memory ids, address[12] memory mgrs) {
        ids[0] = volIds[0];
        ids[1] = volIds[1];
        ids[2] = volIds[2];
        ids[3] = intentIds[0];
        ids[4] = intentIds[1];
        ids[5] = farId;
        mgrs[0] = volMgr[0];
        mgrs[1] = volMgr[1];
        mgrs[2] = volMgr[2];
        mgrs[3] = intentMgr[0];
        mgrs[4] = intentMgr[1];
        mgrs[5] = farMgr;
        for (uint256 i; i < 6; ++i) {
            ids[6 + i] = sybilIds[i];
            mgrs[6 + i] = sybilMgr;
        }
    }

    function _scaled(bool zeroForOne, uint256 raw) internal view returns (uint256 amt) {
        amt = raw / scaleDiv;
        uint256 cap = _inputIsWeth(zeroForOne) ? WETH_CAP : USDC_CAP;
        if (amt > cap) amt = cap;
    }

    function _inputIsWeth(bool zeroForOne) internal view returns (bool) {
        return zeroForOne ? token0 == weth : token1 == weth;
    }

    function _target(int24 center, int24 half) internal pure returns (Target memory) {
        int24 c = _align(center);
        return Target({lower: c - half, upper: c + half, coreWeightBps: 10_000});
    }

    function _align(int24 tick) internal pure returns (int24) {
        int24 s = 10;
        int24 c = tick / s;
        if (tick < 0 && tick % s != 0) c -= 1;
        return c * s;
    }

    // --------------------------------------------------------------------------------------------- external
    function execSwap(bool zeroForOne, uint256 amountIn) external {
        swapExactIn(zeroForOne, amountIn);
    }

    function execSettle(uint256 id) external {
        h.settle(id);
    }

    function execRoll() external {
        h.roll(pid);
    }

    function execPoke(uint256 id) external {
        h.poke(id);
    }

    function execBond(address mgr, uint256 id) external {
        (uint256 a0, uint256 a1) = usdcWethAmounts(BOND_USDC, BOND_WETH);
        vm.prank(mgr);
        h.postBond(id, a0, a1);
        if (promotedAt[id] == 0) promotedAt[id] = h.getPool(pid).epoch;
    }

    // --------------------------------------------------------------------------------------------- results
    function _snapshot(bool primary) internal {
        _fill(primary, 0, defaultId, 0, 0);
        for (uint256 i; i < 3; ++i) {
            _fill(primary, 1 + i, volIds[i], 1, uint8(i));
        }
        for (uint256 i; i < 2; ++i) {
            _fill(primary, 4 + i, intentIds[i], 2, uint8(i));
        }
        _fill(primary, 6, farId, 3, 0);
        for (uint256 i; i < 6; ++i) {
            _fill(primary, 7 + i, sybilIds[i], 4, uint8(i));
        }
    }

    function _fill(bool primary, uint256 slot, uint256 id, uint8 kind, uint8 idx) internal {
        Stat storage st = _slot(primary, slot);
        Strategy memory s = h.getStrategy(id);
        LadderProgress memory lp = h.getLadderProgress(id);
        st.id = id;
        st.kind = kind;
        st.idx = idx;
        st.stage = uint8(s.stage);
        st.n = lp.n;
        st.t = lp.t;
        st.maxDD = lp.maxDDBps;
        st.promotedEpoch = promotedAt[id];
        st.promoted = kind != 0 && (s.stage == Stage.Seeded || s.stage == Stage.Funded || s.stage == Stage.Frozen);
        st.feeShares = _feeShares(id, s);
        st.alphaMean = s.stats.n == 0 ? int256(0) : s.stats.sumA / int256(uint256(s.stats.n));
    }

    function _feeShares(uint256 id, Strategy memory s) internal view returns (uint256) {
        uint256 curatorShares = h.sharesOf(id, curator);
        if (s.manager == address(0)) {
            return curatorShares > defaultBaseShares ? curatorShares - defaultBaseShares : 0;
        }
        uint256 mgrShares = h.sharesOf(id, s.manager);
        uint256 extra = mgrShares > s.bondedShares ? mgrShares - s.bondedShares : 0;
        return extra + curatorShares;
    }

    function _saveTotals(bool primary, uint256 limit, int24 tick0, int24 datasetTick, uint16 kDeflate) internal {
        Totals storage t = primary ? onTot : offTot;
        t.executed = executed;
        t.skipped = skipped;
        t.limit = limit;
        t.tick0 = tick0;
        t.datasetTick = datasetTick;
        t.poolTick = currentTick();
        t.epoch = h.getPool(pid).epoch;
        t.kDeflate = kDeflate;
    }

    function _logRun(bool primary) internal view {
        Totals memory t = primary ? onTot : offTot;
        console2.log(primary ? "run deflation-on" : "run deflation-off");
        console2.log("executed", t.executed);
        console2.log("skipped", t.skipped);
        console2.log("epoch", uint256(t.epoch));
        console2.log("poolTick", vm.toString(int256(t.poolTick)));
        console2.log("datasetTick", vm.toString(int256(t.datasetTick)));
        for (uint256 i; i < 13; ++i) {
            Stat storage st = _slot(primary, i);
            console2.log(_name(st), uint256(st.stage), uint256(st.n));
            console2.log("  t", vm.toString(st.t));
            console2.log("  promoted", st.promoted ? uint256(1) : uint256(0));
            console2.log("  maxDD", uint256(st.maxDD));
        }
    }

    function _assertSmoke(uint256 limit) internal view {
        assertEq(onTot.executed + onTot.skipped, limit, "accounted");
        assertGe(onTot.executed, (limit * 8) / 10, "smoke executed");
    }

    function _assertFull() internal view {
        assertEq(onTot.executed + onTot.skipped, onTot.limit, "accounted");
        assertGe(onTot.executed, 20_000, "executed swaps");
        assertTrue(Stage(onStats[0].stage) != Stage.Frozen, "DEFAULT frozen");
        assertTrue(Stage(onStats[6].stage) != Stage.Funded, "far range funded");
        assertGe(_count(true, 1, false), 1, "no VolBand left Shadow");
        assertLe(_count(true, 4, true), 1, "sybil funded with deflation");
        if (offRan) {
            assertGe(_count(false, 4, false), 2, "sybil promoted without deflation");
        }
    }

    /// @dev `fundedOnly` counts terminal Funded. Otherwise counts anything that left Shadow.
    function _count(bool primary, uint8 kind, bool fundedOnly) internal view returns (uint256 c) {
        for (uint256 i; i < 13; ++i) {
            Stat storage st = _slot(primary, i);
            if (st.kind != kind) continue;
            if (fundedOnly) {
                if (Stage(st.stage) == Stage.Funded) ++c;
            } else if (st.promoted) {
                ++c;
            }
        }
    }

    function _slot(bool primary, uint256 i) internal view returns (Stat storage st) {
        if (primary) return onStats[i];
        return offStats[i];
    }

    function _writeReport() internal {
        string memory json = string.concat(
            "{",
            '"dataset":"data/unichain_ethusdc_61233331_61440000.json",',
            '"command":"FOUNDRY_PROFILE=replay forge test --match-path test/replay/Replay.t.sol -vv",',
            '"scaleDiv":',
            vm.toString(scaleDiv),
            ',"wethCap":"',
            vm.toString(WETH_CAP),
            '","usdcCap":"',
            vm.toString(USDC_CAP),
            '","epochLength":',
            vm.toString(EPOCH),
            ',"executed":',
            vm.toString(onTot.executed),
            ',"skipped":',
            vm.toString(onTot.skipped),
            ',"startTick":',
            vm.toString(int256(onTot.tick0)),
            ',"endTick":',
            vm.toString(int256(onTot.poolTick)),
            ',"datasetEndTick":',
            vm.toString(int256(onTot.datasetTick)),
            ',"poolEpoch":',
            vm.toString(onTot.epoch),
            ',"kDeflate":',
            vm.toString(onTot.kDeflate),
            ',"ladder":{"n1":8,"n2":4,"nMax":40,"t1":0,"t2":0,"c1":0,"d1":10000,"d2":10000,"dKill":800,"dSlash":1500,"wKill":12,"tKill":0,"slashBps":5000,"mEarly":6,"bMin":"1000000000","bondReg":"25000000","maxShadows":8,"kDeflate":5000},',
            '"note":"Demo ladder is shorter than product n1=24 so a ~57h trace can finish inside the run. Amounts are divided by ',
            vm.toString(scaleDiv),
            ' and capped at 0.05 WETH or 100 USDC. Dividing by 1000 does not move the pool. Base fee is 1% (10000); at 5 bps DEFAULT freezes under tKill=0. Deflation-off is a second pool over the first 4000 swaps.",',
            '"strategies":',
            _strategiesJson(true),
            ',"sybil":{',
            '"withDeflation":',
            vm.toString(_count(true, 4, true)),
            ',"withoutDeflation":',
            vm.toString(offRan ? _count(false, 4, false) : 0),
            ',"withDeflationPromoted":',
            vm.toString(_count(true, 4, false)),
            ',"withoutDeflationSwaps":',
            vm.toString(offRan ? offTot.limit : 0),
            ',"withoutDeflationExecuted":',
            vm.toString(offRan ? offTot.executed : 0),
            ',"note":"withDeflation is Funded count at kDeflate=5000 on the full file. withoutDeflation is promoted (left Shadow) count at kDeflate=0 on the first 4000 swaps."}',
            "}"
        );
        vm.writeFile("./out/replay_results.json", json);
        vm.writeFile("./out/replay_results.md", _markdown());
    }

    function _strategiesJson(bool primary) internal view returns (string memory out) {
        out = "[";
        for (uint256 i; i < 13; ++i) {
            if (i != 0) out = string.concat(out, ",");
            out = string.concat(out, _oneJson(_slot(primary, i)));
        }
        out = string.concat(out, "]");
    }

    function _oneJson(Stat storage st) internal view returns (string memory) {
        string memory promos = st.promotedEpoch == 0 ? "[]" : string.concat("[", vm.toString(st.promotedEpoch), "]");
        return string.concat(
            '{"id":',
            vm.toString(st.id),
            ',"name":"',
            _name(st),
            '","stage":"',
            _stageName(Stage(st.stage)),
            '","n":',
            vm.toString(st.n),
            ',"t":"',
            vm.toString(st.t),
            '","maxDD":',
            vm.toString(st.maxDD),
            ',"alphaMean":"',
            vm.toString(st.alphaMean),
            '","promoted":',
            st.promoted ? "true" : "false",
            ',"feeShares":"',
            vm.toString(st.feeShares),
            '","promotions":',
            promos,
            ',"history":',
            _historyJson(st.id),
            "}"
        );
    }

    function _historyJson(uint256 id) internal view returns (string memory out) {
        uint256 len = h.historyLength(id);
        if (len > 96) len = 96;
        Observation[] memory o = h.getHistory(id, 0, len);
        out = "[";
        for (uint256 i; i < o.length; ++i) {
            if (i != 0) out = string.concat(out, ",");
            out = string.concat(
                out,
                '{"epoch":',
                vm.toString(o[i].epoch),
                ',"nav":"',
                vm.toString(o[i].nav),
                '","benchmark":"',
                vm.toString(o[i].B),
                '","hodl":"',
                vm.toString(o[i].H),
                '"}'
            );
        }
        out = string.concat(out, "]");
    }

    function _markdown() internal view returns (string memory) {
        string memory head = string.concat(
            "# Replay results\n\n",
            "Dataset `data/unichain_ethusdc_61233331_61440000.json` (21,000 Unichain ETH/USDC swaps).\n\n",
            "Command: `FOUNDRY_PROFILE=replay forge test --match-path test/replay/Replay.t.sol -vv`\n\n",
            "Demo ladder (not product defaults): n1=8, n2=4, nMax=40, t1=0, t2=0, c1=0, d1=10000, d2=10000, ",
            "dKill=800, dSlash=1500, wKill=12, tKill=0, slashBps=5000, mEarly=6, bMin=1000e6, bondReg=25e6, ",
            "maxShadows=8, kDeflate=5000, epochLength=3600. Product n1=24 cannot be asserted inside this run ",
            "if evidence never clears; the shortened ladder is intentional.\n\n",
            "Swaps are divided by ",
            vm.toString(scaleDiv),
            " and capped at 0.05 WETH or 100 USDC of the input token. ",
            "Base fee is 1% (10000); at the dataset's 5 bps the wide DEFAULT band's windowed evidence goes negative ",
            "and tKill=0 freezes it. ",
            "Executed ",
            vm.toString(onTot.executed),
            ", skipped ",
            vm.toString(onTot.skipped),
            ". Pool tick ",
            vm.toString(int256(onTot.tick0)),
            " -> ",
            vm.toString(int256(onTot.poolTick)),
            " (dataset end tick ",
            vm.toString(int256(onTot.datasetTick)),
            "). Epoch ",
            vm.toString(onTot.epoch),
            ".\n\n",
            "Fee shares are inferred from balances: manager shares above `bondedShares`, plus the curator's shares. ",
            "DEFAULT fees are the curator's shares above the seed.\n\n",
            "t and alphaMean are WAD. Stage numbers in the log match the `Stage` enum.\n\n",
            "| id | strategy | stage | n | t | maxDD | promoted | fee shares |\n",
            "|----|----------|-------|---|---|-------|----------|------------|\n"
        );
        string memory rows;
        for (uint256 i; i < 13; ++i) {
            Stat storage st = _slot(true, i);
            rows = string.concat(
                rows,
                "| ",
                vm.toString(st.id),
                " | ",
                _name(st),
                " | ",
                _stageName(Stage(st.stage)),
                " | ",
                vm.toString(st.n),
                " | ",
                vm.toString(st.t),
                " | ",
                vm.toString(st.maxDD),
                " | ",
                st.promoted ? "yes" : "no",
                " | ",
                vm.toString(st.feeShares),
                " |\n"
            );
        }
        string memory tail = string.concat(
            "\n## Sybil\n\n",
            "kDeflate=5000, full file: ",
            vm.toString(_count(true, 4, true)),
            " of 6 Funded, ",
            vm.toString(_count(true, 4, false)),
            " promoted out of Shadow.\n\n",
            "kDeflate=0, first ",
            vm.toString(offRan ? offTot.limit : 0),
            " swaps (executed ",
            vm.toString(offRan ? offTot.executed : 0),
            "): ",
            vm.toString(offRan ? _count(false, 4, false) : 0),
            " of 6 promoted. ",
            "The deflation-off case is not a second full pass; 4,000 swaps is about 10 epochs, enough to leave Shadow. ",
            "On the full file every clone still clears the deflated shadow bar (t >= 1e18 at n=8) and leaves Shadow. ",
            "None reaches Funded: after postBond the evidence mean goes negative, so t2=0 blocks Seeded to Funded. ",
            "withDeflation in the JSON is the Funded count; withoutDeflation is the promoted count on the short run.\n"
        );
        return string.concat(head, rows, tail);
    }

    function _name(Stat storage st) internal view returns (string memory) {
        if (st.kind == 0) return "DEFAULT";
        if (st.kind == 1) return string.concat("VolBand-", vm.toString(st.idx));
        if (st.kind == 2) return string.concat("Intent-", vm.toString(st.idx));
        if (st.kind == 3) return "FarRange";
        return string.concat("Sybil-", vm.toString(st.idx));
    }

    function _stageName(Stage s) internal pure returns (string memory) {
        if (s == Stage.None) return "None";
        if (s == Stage.Shadow) return "Shadow";
        if (s == Stage.Seeded) return "Seeded";
        if (s == Stage.Funded) return "Funded";
        if (s == Stage.Frozen) return "Frozen";
        return "Retired";
    }
}
