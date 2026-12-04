// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {AgentGate} from "../../src/agent/AgentGate.sol";
import {MockAgentID} from "../mocks/MockAgentID.sol";

contract AgentGateTest is Test {
    MockAgentID id;
    AgentGate gate;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    event Registered(address indexed user, uint64 at);
    event CheckedIn(address indexed user, uint32 day, uint32 streak, uint32 totalCheckIns);

    function setUp() public {
        vm.warp(1_800_000_000);
        id = new MockAgentID(address(this));
        gate = new AgentGate(address(id));
        id.mint(alice, "alice");
    }

    function test_constructorRejectsEOA() public {
        vm.expectRevert(AgentGate.InvalidRegistry.selector);
        new AgentGate(address(0x1234));
    }

    function test_registerRequiresAgentId() public {
        vm.prank(bob);
        vm.expectRevert(AgentGate.NoAgentID.selector);
        gate.register();
    }

    function test_registerOnce() public {
        vm.startPrank(alice);
        vm.expectEmit(true, false, false, true);
        emit Registered(alice, uint64(block.timestamp));
        gate.register();
        assertTrue(gate.isVerified(alice));
        assertEq(gate.totalRegistered(), 1);
        vm.expectRevert(AgentGate.AlreadyRegistered.selector);
        gate.register();
        vm.stopPrank();
    }

    function test_checkInRequiresRegistration() public {
        vm.prank(alice);
        vm.expectRevert(AgentGate.NotRegistered.selector);
        gate.checkIn();
    }

    function test_checkInOncePerDayAndStreak() public {
        vm.startPrank(alice);
        gate.register();
        gate.checkIn();
        vm.expectRevert(AgentGate.AlreadyCheckedIn.selector);
        gate.checkIn();

        vm.warp(block.timestamp + 1 days);
        gate.checkIn();
        assertEq(gate.profileOf(alice).streak, 2);

        vm.warp(block.timestamp + 3 days); // gap resets streak
        gate.checkIn();
        assertEq(gate.profileOf(alice).streak, 1);
        assertEq(gate.profileOf(alice).totalCheckIns, 3);
        vm.stopPrank();
    }

    function test_lostAgentIdUnverifiesAndBlocksCheckIn() public {
        vm.prank(alice);
        gate.register();
        id.burn("alice");
        assertFalse(gate.isVerified(alice));
        vm.prank(alice);
        vm.expectRevert(AgentGate.NoAgentID.selector);
        gate.checkIn();
    }

    function test_mockIsSoulbound() public {
        vm.prank(alice);
        vm.expectRevert();
        id.transferFrom(alice, bob, uint256(keccak256("alice")));
    }

    function testFuzz_streakNeverExceedsTotal(uint8 gaps) public {
        vm.startPrank(alice);
        gate.register();
        uint256 t = block.timestamp;
        for (uint256 i; i < 10; ++i) {
            gate.checkIn();
            t += 1 days + uint256(gaps % 3) * 1 days;
            vm.warp(t); // explicit local: via_ir may cache block.timestamp across warps
        }
        AgentGate.Profile memory p = gate.profileOf(alice);
        assertLe(p.streak, p.totalCheckIns);
        vm.stopPrank();
    }
}
