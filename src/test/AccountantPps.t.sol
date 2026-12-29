// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.23;

import {Test} from "forge-std/Test.sol";
import {IVault} from "@yearn-vaults/interfaces/IVault.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {Accountant} from "../periphery/Accountant.sol";

/// @dev This contract supplies the three vault getters used by Accountant.report.
contract AccountantPpsTest is Test {

    Accountant internal accountant;
    address internal constant STRATEGY = address(123);
    uint256 public totalSupply;
    uint256 public totalAssets;

    function setUp() public {
        accountant = new Accountant(address(this), address(456), 0, 10_000);
        accountant.addVault(address(this));
        totalSupply = 100 ether;
        totalAssets = 80 ether;
    }

    function strategies(
        address
    ) external view returns (IVault.StrategyParams memory params) {
        params.current_debt = totalAssets;
    }

    function _report(
        uint256 gain,
        uint256 loss
    ) internal returns (uint256 fee) {
        uint256 refund;
        (fee, refund) = accountant.report(STRATEGY, gain, loss);
        assertEq(refund, 0);
    }

    function test_recovery() public {
        assertEq(_report(40 ether, 0), 16 ether);
        assertEq(_report(20 ether + 1, 0), 0); // One wei of fee would mint two share units.
        assertEq(_report(20 ether + 2, 0), 1);
    }

    function test_multipleReports() public {
        totalAssets = 100 ether;
        assertEq(_report(0, 12 ether), 0);
        totalAssets -= 12 ether;
        assertEq(_report(0, 8 ether), 0);
        totalAssets -= 8 ether;
        assertEq(_report(10 ether, 0), 0);
        totalAssets += 10 ether;
        assertEq(_report(30 ether, 0), 18 ether); // Use the updated 0.90 PPS.
    }

    function test_zeroAssets() public {
        totalAssets = 0;
        assertEq(_report(101 ether, 0), 0);
        totalSupply = 0;
        assertEq(_report(1 ether, 0), 1 ether);
    }

    function test_healthChecks() public {
        accountant.setCustomConfig(address(this), 1000, 500);
        vm.expectRevert("too much gain");
        accountant.report(STRATEGY, 9 ether, 0);
        vm.expectRevert("too much loss");
        accountant.report(STRATEGY, 0, 5 ether);
        accountant.turnOffHealthCheck(address(this), STRATEGY);
        assertEq(_report(40 ether, 0), 16 ether);
        vm.expectRevert("too much gain");
        accountant.report(STRATEGY, 40 ether, 0);
    }

    function testFuzz_noShortfall(
        uint96 assets,
        uint96 gain
    ) public {
        totalAssets = assets;
        totalSupply = assets;
        assertEq(_report(gain, 0), gain);
        totalAssets++;
        assertEq(_report(gain, 0), gain);
    }

    function testFuzz_partialAndExactRecovery(
        uint96 supply,
        uint96 assets,
        uint96 gain
    ) public {
        totalSupply = bound(supply, 1, type(uint96).max);
        totalAssets = bound(assets, 0, totalSupply - 1);
        uint256 needed = totalSupply - totalAssets;
        assertEq(_report(bound(gain, 0, needed - 1), 0), 0);
        assertEq(_report(needed, 0), 0);
    }

    function testFuzz_excessProfit(
        uint96 supply,
        uint96 assets,
        uint96 excess
    ) public {
        totalSupply = bound(supply, 2, type(uint96).max);
        totalAssets = bound(assets, 1, totalSupply - 1);
        uint256 gain = totalSupply - totalAssets + excess;
        uint256 fee = _report(gain, 0);

        // VaultV3 rounds up when converting the fee. One more wei must exceed the fee share budget.
        uint256 minted = Math.ceilDiv(fee * totalSupply, totalAssets);
        assertLe(minted, excess);
        assertGe(totalAssets + gain, totalSupply + minted);
        assertGt(Math.ceilDiv((fee + 1) * totalSupply, totalAssets), excess);
    }

}
