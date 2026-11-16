// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Ownable} from "solady/auth/Ownable.sol";
import {TenureFixture} from "../utils/TenureFixture.sol";
import {ITenureErrors} from "../../src/interfaces/ITenureErrors.sol";
import {ITenureHook} from "../../src/interfaces/ITenureHook.sol";
import {AllowlistGate} from "../../src/gates/AllowlistGate.sol";
import {ERC20BalanceGate} from "../../src/gates/ERC20BalanceGate.sol";
import {MockERC20} from "../../src/mocks/MockERC20.sol";
import {CreateParams, RegisterParams, Target, Stage} from "../../src/interfaces/ITenureTypes.sol";

/// @dev `canDeposit` reverts. The hook's staticcall must deny.
contract RevertGate {
    error Nope();

    function canDeposit(address, uint256) external pure returns (bool) {
        revert Nope();
    }
}

/// @dev Returns the word 0 (32 bytes). Anything other than exactly 1 denies.
contract ZeroGate {
    function canDeposit(address, uint256) external pure returns (uint256) {
        return 0;
    }
}

/// @dev First word is 1, but the return is 64 bytes. Length other than 32 denies.
contract OversizeGate {
    function canDeposit(address, uint256) external pure returns (bool) {
        assembly {
            mstore(0x00, 1)
            mstore(0x20, 1)
            return(0x00, 64)
        }
    }
}

/// @dev Unbounded loop. The hook forwards at most 100_000 gas, so the staticcall stops inside that stipend.
///      `result` is named so the compiler accepts the function; the loop never returns it.
contract GasGriefGate {
    function canDeposit(address, uint256) external pure returns (bool result) {
        result = false;
        assembly {
            let x := 1
            for {} 1 {} {
                x := keccak256(0x00, 0x20)
                mstore(0x00, x)
            }
        }
    }
}

/// @notice A6.3 — allowlist and balance gates, plus a gate that reverts, lies, or burns the stipend.
contract GateTest is TenureFixture {
    function test_Allowlist_ShadowGatePersists_WithdrawUngated() public {
        AllowlistGate allow = new AllowlistGate();
        assertEq(allow.owner(), address(this));
        vm.prank(alice);
        vm.expectRevert(Ownable.Unauthorized.selector);
        allow.allow(alice, true);
        // Same answer for every strategy id.
        assertFalse(allow.canDeposit(alice, 1));
        assertFalse(allow.canDeposit(alice, 99));

        _loosePool();
        uint256 id = _promote(address(allow));

        _expectDenied(id, alice);
        allow.allow(alice, true);
        assertTrue(allow.canDeposit(alice, 1));
        assertTrue(allow.canDeposit(alice, 99));
        uint256 sh = _deposit(id, alice);
        assertEq(h.sharesOf(id, alice), sh);

        // The bit can flip after promotion. setGate cannot: the strategy is Funded.
        allow.allow(alice, false);
        assertFalse(allow.canDeposit(alice, id));
        _expectDenied(id, alice);
        assertEq(h.sharesOf(id, alice), sh);

        uint256 bal0 = token0.balanceOf(alice);
        uint256 bal1 = token1.balanceOf(alice);
        vm.prank(alice);
        (uint256 o0, uint256 o1) = h.withdraw(id, sh, 0, 0);
        assertEq(h.sharesOf(id, alice), 0);
        assertGt(o0 + o1, 0);
        assertEq(token0.balanceOf(alice), bal0 + o0);
        assertEq(token1.balanceOf(alice), bal1 + o1);
    }

    function test_ERC20Balance_BelowDenied_AtOrAboveAccepted() public {
        MockERC20 token = new MockERC20("Gate", "GATE", 18);
        uint256 minimum = 1000 ether;
        ERC20BalanceGate gate = new ERC20BalanceGate(address(token), minimum);
        assertEq(gate.token(), address(token));
        assertEq(gate.minimum(), minimum);

        _loosePool();
        uint256 id = _promote(address(gate));

        token.mint(alice, minimum - 1);
        assertFalse(gate.canDeposit(alice, 1));
        assertFalse(gate.canDeposit(alice, id));
        _expectDenied(id, alice);

        token.mint(bob, minimum);
        assertTrue(gate.canDeposit(bob, 1));
        assertTrue(gate.canDeposit(bob, id));
        uint256 bobSh = _deposit(id, bob);
        assertEq(h.sharesOf(id, bob), bobSh);

        token.mint(alice, 1);
        assertEq(token.balanceOf(alice), minimum);
        assertTrue(gate.canDeposit(alice, 7));
        uint256 aliceSh = _deposit(id, alice);
        assertEq(h.sharesOf(id, alice), aliceSh);
    }

    function test_Malicious_RevertZeroAndOversize_NoMint() public {
        _loosePool();
        _expectDenied(_promote(address(new RevertGate())), alice);
        _expectDenied(_promote(address(new ZeroGate())), alice);
        _expectDenied(_promote(address(new OversizeGate())), alice);
    }

    function test_GasGrief_StipendDeniesAndCallReturns() public {
        _loosePool();
        uint256 id = _promote(address(new GasGriefGate()));
        uint256 total = h.getStrategy(id).totalShares;
        (uint256 a0, uint256 a1) = _amounts();

        uint256 before = gasleft();
        vm.prank(alice);
        (bool ok, bytes memory ret) =
            address(h).call{gas: 10_000_000}(abi.encodeCall(ITenureHook.deposit, (id, a0, a1, 0)));
        uint256 used = before - gasleft();

        // The deposit call returned GateDenied after about 113k gas (the 100_000 stipend plus the revert path).
        // An escaped loop would burn the 10_000_000 stipend and come back with empty returndata.
        assertFalse(ok);
        assertEq(ret, abi.encodeWithSelector(ITenureErrors.GateDenied.selector));
        assertGt(used, 100_000);
        assertLt(used, 500_000);
        assertGt(gasleft(), 20_000_000);
        assertEq(h.sharesOf(id, alice), 0);
        assertEq(h.getStrategy(id).totalShares, total);
    }

    /// @dev Gate is set while the strategy is Shadow. `postBond` does not call `deposit`, so a denying gate
    ///      still lets the manager bond. Only the later Funded `deposit` is gated. The address survives promotion.
    function _promote(address gate) internal returns (uint256 id) {
        int24 mid = initTick();
        RegisterParams memory p = RegisterParams({
            pool: pid,
            manager: manager1,
            operator: bob,
            program: address(0),
            programParams: "",
            initialTarget: Target({lower: mid - 600, upper: mid + 600, coreWeightBps: 10_000}),
            perfFeeBps: 0,
            gate: address(0),
            backtestHash: bytes32(0),
            claimedAlphaBps: 0,
            claimedDDBps: 0,
            agentId: 0
        });
        vm.prank(manager1);
        id = h.registerStrategy(p);
        vm.prank(manager1);
        h.setGate(id, gate);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Shadow));
        assertEq(h.getStrategy(id).gate, gate);

        _settle(id);
        (uint256 a0, uint256 a1) = usdcWethAmounts(5000 * USDC_UNIT, 2 ether);
        vm.prank(manager1);
        h.postBond(id, a0, a1);
        _settle(id);
        assertEq(uint256(h.getStrategy(id).stage), uint256(Stage.Funded));
        assertEq(h.getStrategy(id).gate, gate);
    }

    function _expectDenied(uint256 id, address who) internal {
        uint256 held = h.sharesOf(id, who);
        uint256 total = h.getStrategy(id).totalShares;
        (uint256 a0, uint256 a1) = _amounts();
        vm.prank(who);
        vm.expectRevert(ITenureErrors.GateDenied.selector);
        h.deposit(id, a0, a1, 0);
        assertEq(h.sharesOf(id, who), held);
        assertEq(h.getStrategy(id).totalShares, total);
    }

    function _deposit(uint256 id, address who) internal returns (uint256 sh) {
        (uint256 a0, uint256 a1) = _amounts();
        vm.prank(who);
        sh = h.deposit(id, a0, a1, 1);
        assertGt(sh, 0);
    }

    function _amounts() internal view returns (uint256 a0, uint256 a1) {
        (a0, a1) = usdcWethAmounts(2000 * USDC_UNIT, 1 ether);
    }

    function _loosePool() internal {
        CreateParams memory c = defaultParams();
        c.ladder.n1 = 1;
        c.ladder.n2 = 1;
        c.ladder.nMax = 10;
        c.ladder.t1 = 0;
        c.ladder.t2 = 0;
        c.ladder.c1 = 0;
        c.ladder.d1 = 10_000;
        c.ladder.d2 = 10_000;
        c.ladder.dKill = 10_000;
        c.ladder.bMin = 1000 * USDC_UNIT;
        createPoolWith(c);
    }

    function _settle(uint256 id) internal {
        vm.warp(block.timestamp + 600);
        h.roll(pid);
        h.settle(id);
    }
}
