// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.23;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";
import {IVault} from "@yearn-vaults/interfaces/IVault.sol";
import {IVaultFactory} from "@yearn-vaults/interfaces/IVaultFactory.sol";
import {Roles} from "@yearn-vaults/interfaces/Roles.sol";
import {Accountant} from "../src/periphery/Accountant.sol";
import {YBoldAccountant} from "../src/periphery/YBoldAccountant.sol";
import {LV2SPStakerStrategy} from "../src/Staker.sol";

/// @notice Deploy and validate the replacement. RoboWoofy handles both timelock transactions.
contract DeployYBoldAccountant is Script {

    IVault public constant VAULT = IVault(0x9F4330700a36B29952869fac9b33f45EEdd8A3d8);
    Accountant public constant LEGACY = Accountant(0x53acEBB9470Cfc9D231075154f5dcF1586A4c6fa);
    address public constant STAKER = 0x23346B04a7f55b8760E5860AA5A77383D63491cD;
    address public constant TIMELOCK = 0x88Ba032be87d5EF1fbE87336B7090767F367BF73;
    address public constant LIMIT_MODULE = 0x746C238E34a6dBFE1d35d50471467Bd7Bf898f62;

    function run() external returns (YBoldAccountant next) {
        _checkVault();
        vm.broadcast();
        next = new YBoldAccountant();
        console2.log("New Accountant", address(next));
        validate(next);
        console2.log("Runtime code hash");
        console2.logBytes32(address(next).codehash);
    }

    /// @notice Read-only deployment checks. Repeat with the address from the confirmed receipt.
    function validate(
        YBoldAccountant next
    ) public view {
        _checkVault();
        require(address(next).codehash == keccak256(type(YBoldAccountant).runtimeCode), "unexpected code");
        require(next.vaults(address(VAULT)), "vault not added");
        require(next.feeManager() == LEGACY.feeManager() && next.futureFeeManager() == address(0), "fee manager");
        require(next.vaultManager() == LEGACY.vaultManager(), "vault manager");
        require(next.feeRecipient() == address(LEGACY), "forwarding route");
        Accountant.Fee memory oldConfig = LEGACY.getVaultConfig(address(VAULT));
        Accountant.Fee memory newConfig = next.getVaultConfig(address(VAULT));
        require(oldConfig.maxGain == newConfig.maxGain && oldConfig.maxLoss == newConfig.maxLoss, "health checks");
    }

    function _checkVault() internal view {
        require(block.chainid == 1, "not mainnet");
        require(VAULT.accountant() == address(LEGACY), "unexpected accountant");
        require(VAULT.roles(TIMELOCK) & Roles.ACCOUNTANT_MANAGER != 0, "missing role");
        require(VAULT.profitMaxUnlockTime() == 0 && VAULT.balanceOf(address(VAULT)) == 0, "profit locking");
        require(VAULT.deposit_limit_module() == LIMIT_MODULE, "deposit limit module");
        require(address(LV2SPStakerStrategy(STAKER).ACCOUNTANT()) == address(LEGACY), "staker accountant");
        require(LEGACY.feeRecipient() == STAKER, "legacy recipient");
        (uint16 bps,) = IVaultFactory(address(uint160(VAULT.FACTORY()))).protocol_fee_config(address(VAULT));
        require(bps == 0, "protocol fee");
    }

}
