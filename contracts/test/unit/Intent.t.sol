// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test, Vm} from "forge-std/Test.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {Fx} from "../utils/Fx.sol";
import {IntentLib} from "../../src/libraries/IntentLib.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {ITenureEvents} from "../../src/interfaces/ITenureEvents.sol";
import {RegisterParams, Target, Strategy, Stage} from "../../src/interfaces/ITenureTypes.sol";

/// @notice A3.2 — digest matches `fixtures/eip712.json` (viem `hashTypedData` for the placeholder verifier).
contract IntentLibTest is Test {
    function test_Eip712_DigestMatchesFixture() public {
        if (!Fx.exists("eip712.json")) vm.skip(true);
        string memory json = Fx.load("eip712.json");
        uint256 n = Fx.count(json);
        assertGe(n, 12);
        for (uint256 c; c < n; ++c) {
            _check(json, c);
        }
    }

    function _check(string memory json, uint256 c) internal pure {
        string memory base = string.concat(".cases[", vm.toString(c), "]");
        string memory name = vm.parseJsonString(json, string.concat(base, ".name"));
        uint256 chainId = Fx.u(json, string.concat(base, ".input.domain.chainId"));
        address verifier =
            vm.parseAddress(vm.parseJsonString(json, string.concat(base, ".input.domain.verifyingContract")));
        uint256 strategyId = Fx.u(json, string.concat(base, ".input.message.strategyId"));
        int24 lo = int24(Fx.i(json, string.concat(base, ".input.message.tickLower")));
        int24 hi = int24(Fx.i(json, string.concat(base, ".input.message.tickUpper")));
        uint16 core = uint16(Fx.u(json, string.concat(base, ".input.message.coreWeightBps")));
        uint64 nonce = uint64(Fx.u(json, string.concat(base, ".input.message.nonce")));
        uint64 deadline = uint64(Fx.u(json, string.concat(base, ".input.message.deadline")));

        bytes32 got = IntentLib.digest(chainId, verifier, strategyId, lo, hi, core, nonce, deadline);
        bytes32 want = vm.parseBytes32(vm.parseJsonString(json, string.concat(base, ".output.digest")));
        assertEq(got, want, name);

        bytes memory sig = vm.parseBytes(vm.parseJsonString(json, string.concat(base, ".output.signature")));
        address signer = vm.parseAddress(vm.parseJsonString(json, string.concat(base, ".input.signer")));
        assertEq(_recover(got, sig), signer, name);
    }

    function _recover(bytes32 hash, bytes memory sig) internal pure returns (address) {
        require(sig.length == 65, "sig");
        bytes32 r;
        bytes32 s;
        uint8 v;
        assembly ("memory-safe") {
            r := mload(add(sig, 0x20))
            s := mload(add(sig, 0x40))
            v := byte(0, mload(add(sig, 0x60)))
        }
        return ecrecover(hash, v, r, s);
    }
}

/// @notice `submitTarget` checks the signature, nonce, deadline, and pool policy, then applies the target.
contract IntentHookTest is TenureFixture {
    uint256 internal opKey = 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d;
    address internal op;

    function setUp() public override {
        super.setUp();
        op = vm.addr(opKey);
        createDefaultPool();
    }

    function test_SubmitTarget_OperatorAppliesAndReplayReverts() public {
        uint256 id = _register(manager1, op);
        Target memory t = _band();
        uint64 deadline = uint64(block.timestamp + 1 days);

        vm.recordLogs();
        _submit(id, t, 1, deadline, opKey);
        _assertTargetApplied(id, t);

        Strategy memory s = h.getStrategy(id);
        assertGt(s.legCount, 0);
        assertEq(s.target.lower, t.lower);
        assertEq(s.target.upper, t.upper);
        assertEq(s.nonce, 1);
        assertEq(s.lastTargetAt, block.timestamp);
        assertEq(h.DOMAIN_SEPARATOR(), IntentLib.domainSeparator(block.chainid, address(hook)));
        assertEq(
            h.intentDigest(id, t, 2, deadline),
            IntentLib.digest(block.chainid, address(hook), id, t.lower, t.upper, t.coreWeightBps, 2, deadline)
        );

        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.BadNonce.selector, uint64(2), uint64(1)));
        _submit(id, t, 1, deadline, opKey);

        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.PolicyCooldown.selector, uint64(block.timestamp + 60)));
        _submit(id, t, 2, deadline, opKey);
    }

    function _assertTargetApplied(uint256 id, Target memory t) internal view {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        bytes32 topic = keccak256("TargetApplied(uint256,int24,int24,uint16,uint8)");
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].topics.length == 0 || logs[i].topics[0] != topic) continue;
            assertEq(logs[i].topics[1], bytes32(id));
            (int24 lower, int24 upper, uint16 core, uint8 legs) =
                abi.decode(logs[i].data, (int24, int24, uint16, uint8));
            assertEq(lower, t.lower);
            assertEq(upper, t.upper);
            assertEq(uint256(core), uint256(t.coreWeightBps));
            assertGt(legs, 0);
            return;
        }
        revert("TargetApplied missing");
    }

    function test_SubmitTarget_ManagerAndStranger() public {
        uint256 mgrKey = 0xA11CE;
        address mgr = vm.addr(mgrKey);
        _fundAndApprove(mgr);
        uint256 id = _register(mgr, op);
        Target memory t = _band();
        uint64 deadline = uint64(block.timestamp + 1 days);

        vm.prank(alice);
        _submit(id, t, 1, deadline, mgrKey);
        assertEq(h.getStrategy(id).nonce, 1);

        bytes memory junk = abi.encodePacked(bytes32(uint256(1)), bytes32(uint256(2)), uint8(27));
        vm.expectRevert(ITenureErrors.InvalidSignature.selector);
        h.submitTarget(id, t, 2, deadline, junk);
    }

    function test_SubmitTarget_PolicyAndDeadline() public {
        uint256 id = _register(manager1, op);
        uint64 deadline = uint64(block.timestamp + 1 days);
        int24 mid = initTick();

        Target memory narrow = Target({lower: mid, upper: mid + 10, coreWeightBps: 10_000});
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.PolicyWidth.selector, int24(10)));
        _submit(id, narrow, 1, deadline, opKey);

        Target memory wide = Target({lower: mid - 3000, upper: mid + 3000, coreWeightBps: 10_000});
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.PolicyWidth.selector, int24(6000)));
        _submit(id, wide, 1, deadline, opKey);

        Target memory skew = Target({lower: mid - 5, upper: mid + 195, coreWeightBps: 10_000});
        vm.expectRevert(ITenureErrors.MisalignedTicks.selector);
        _submit(id, skew, 1, deadline, opKey);

        Target memory far = Target({lower: mid + 4000, upper: mid + 4200, coreWeightBps: 10_000});
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.PolicyOffset.selector, int24(4100)));
        _submit(id, far, 1, deadline, opKey);

        Target memory heavy = _band();
        heavy.coreWeightBps = 10_001;
        vm.expectRevert(ITenureErrors.InvalidTarget.selector);
        _submit(id, heavy, 1, deadline, opKey);

        vm.warp(1000);
        uint64 past = 999;
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.Expired.selector, past));
        _submit(id, _band(), 1, past, opKey);

        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.BadNonce.selector, uint64(1), uint64(5)));
        _submit(id, _band(), 5, uint64(block.timestamp + 1 days), opKey);
    }

    function test_SubmitTarget_Erc1271Manager() public {
        Always1271 wallet = new Always1271();
        usdc.mint(address(wallet), 1000 * USDC_UNIT);
        RegisterParams memory p = _params(manager1, op);
        p.manager = address(wallet);
        uint256 id = wallet.register(address(hook), address(usdc), abi.encodeCall(h.registerStrategy, (p)));
        Target memory t = _band();
        uint64 deadline = uint64(block.timestamp + 1 days);
        h.submitTarget(id, t, 1, deadline, hex"01");
        assertEq(h.getStrategy(id).target.lower, t.lower);
        assertEq(h.getStrategy(id).manager, address(wallet));
    }

    function test_SubmitTarget_RetiredReverts() public {
        uint256 id = _register(manager1, op);
        vm.prank(manager1);
        h.retire(id);
        vm.expectRevert(abi.encodeWithSelector(ITenureErrors.WrongStage.selector, Stage.Retired));
        _submit(id, _band(), 1, uint64(block.timestamp + 1 days), opKey);
    }

    function _register(address mgr, address operator_) internal returns (uint256 id) {
        vm.prank(mgr);
        id = h.registerStrategy(_params(mgr, operator_));
    }

    function _params(address mgr, address operator_) internal view returns (RegisterParams memory p) {
        Target memory t = _band();
        p = RegisterParams({
            pool: pid,
            manager: mgr,
            operator: operator_,
            program: address(0),
            programParams: "",
            initialTarget: t,
            perfFeeBps: 100,
            gate: address(0),
            backtestHash: bytes32(0),
            claimedAlphaBps: 0,
            claimedDDBps: 0,
            agentId: 0
        });
    }

    function _band() internal view returns (Target memory) {
        int24 mid = initTick();
        return Target({lower: mid - 100, upper: mid + 100, coreWeightBps: 10_000});
    }

    function _submit(uint256 id, Target memory t, uint64 nonce, uint64 deadline, uint256 key) internal {
        bytes32 dig =
            IntentLib.digest(block.chainid, address(hook), id, t.lower, t.upper, t.coreWeightBps, nonce, deadline);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, dig);
        h.submitTarget(id, t, nonce, deadline, abi.encodePacked(r, s, v));
    }
}

/// @dev Contract manager: ERC-1271 accepts any signature bytes.
contract Always1271 {
    function register(address hook, address token, bytes calldata data) external returns (uint256 id) {
        (bool ok,) = token.call(abi.encodeWithSignature("approve(address,uint256)", hook, type(uint256).max));
        require(ok, "approve");
        bytes memory ret;
        (ok, ret) = hook.call(data);
        require(ok, "register");
        id = abi.decode(ret, (uint256));
    }

    function isValidSignature(bytes32, bytes calldata) external pure returns (bytes4) {
        return 0x1626ba7e;
    }
}
