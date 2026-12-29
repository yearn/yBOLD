// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.23;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Accountant} from "./Accountant.sol";

/// @notice Mainnet yBOLD replacement. st-yBOLD still claims from its immutable original Accountant.
contract YBoldAccountant is Accountant {

    address public constant YBOLD = 0x9F4330700a36B29952869fac9b33f45EEdd8A3d8;
    address public constant LEGACY_ACCOUNTANT = 0x53acEBB9470Cfc9D231075154f5dcF1586A4c6fa;
    address public constant SMS = 0x16388463d60FFE0661Cf7F1f31a7D658aC790ff7;

    constructor() Accountant(SMS, LEGACY_ACCOUNTANT, 0, 10_000) {
        vaults[YBOLD] = true;
        emit VaultChanged(YBOLD, ChangeType.ADDED);
    }

    /// @notice Anyone can forward accumulated yBOLD before st-yBOLD reports.
    function forwardFees() external {
        uint256 amount = ERC20(YBOLD).balanceOf(address(this));
        if (amount != 0) _distribute(YBOLD, amount);
    }

    /// @dev The Staker's collection address cannot change.
    function setFeeRecipient(
        address
    ) external pure override {
        revert("fixed recipient");
    }

}
