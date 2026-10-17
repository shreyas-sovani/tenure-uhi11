// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Stage, Ladder} from "../interfaces/ITenureTypes.sol";
import {Fixed} from "./Fixed.sol";

/// @title Ladder rules (PRD §7.7), pure evaluation. State changes are applied by the hook.
library LadderLib {
    struct Input {
        Stage stage;
        uint32 n;
        int256 t;
        int256 tWindow;
        uint32 maxDDBps;
        uint16 consBps;
        uint8 shadowsByManager;
        uint256 fundedCount;
        uint8 maxFunded;
    }

    struct Result {
        Stage next;
        bool eligibleSeeded;
        bool fundedBlocked;
        bool frozen;
        bool slash;
        bool retired;
    }

    /// @dev t1 + kDeflate * floor(log2(shadows)) (kDeflate in bps), WAD-scaled.
    function deflatedT1(int128 t1, uint16 kDeflate, uint256 shadows) internal pure returns (int256) {
        return int256(t1) + int256((uint256(kDeflate) * Fixed.floorLog2(shadows) * Fixed.WAD) / Fixed.BPS);
    }

    function evaluate(Input memory i, Ladder memory p) internal pure returns (Result memory out) {
        out.next = i.stage;
        if (i.stage == Stage.Shadow) {
            out.eligibleSeeded = i.n >= p.n1 && i.t >= deflatedT1(p.t1, p.kDeflate, i.shadowsByManager)
                && i.maxDDBps <= p.d1 && i.consBps >= p.c1;
            if (i.n >= p.nMax && !out.eligibleSeeded) {
                out.next = Stage.Retired;
                out.retired = true;
            }
        } else if (i.stage == Stage.Seeded) {
            if (i.maxDDBps >= p.dKill) {
                out.next = Stage.Frozen;
                out.frozen = true;
            } else if (i.n >= p.n2 && i.t >= p.t2 && i.maxDDBps <= p.d2) {
                if (i.fundedCount < i.maxFunded) out.next = Stage.Funded;
                else out.fundedBlocked = true;
            }
        } else if (i.stage == Stage.Funded) {
            if (i.maxDDBps >= p.dKill || (i.n >= p.wKill && i.tWindow < p.tKill)) {
                out.next = Stage.Frozen;
                out.frozen = true;
            }
            if (i.maxDDBps >= p.dSlash || (out.frozen && i.n < p.mEarly)) out.slash = true;
        }
    }
}
