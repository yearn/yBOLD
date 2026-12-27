// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.23;

import {IVault} from "@yearn-vaults/interfaces/IVault.sol";

/// @title PassThroughAccountant
/// @notice Charges all of yBOLD's profit as fees for ysyBOLD, also after a loss.
///         Profit never covers a loss, so a loss lowers yBOLD's price per share for good
contract PassThroughAccountant {

    /// @notice yBOLD
    IVault public constant VAULT = IVault(0x9F4330700a36B29952869fac9b33f45EEdd8A3d8);

    /// @notice The accountant that ysyBOLD collects its yield from
    address public constant PREVIOUS_ACCOUNTANT = 0x53acEBB9470Cfc9D231075154f5dcF1586A4c6fa;

    /// @notice Called by the vault when it processes a report
    /// @dev BOLD sent straight to the vault isn't charged. It's the only way to raise the price per share
    /// @param _strategy Strategy that is reporting, or the vault itself for BOLD sent straight to it
    /// @param _gain Amount of the gain, if any
    /// @return Amount to charge
    /// @return Amount to refund, always 0
    function report(
        address _strategy,
        uint256 _gain,
        uint256 /*_loss*/
    ) external returns (uint256, uint256) {
        require(msg.sender == address(VAULT), "!vault");
        distribute();
        return (_strategy == address(VAULT) ? 0 : _gain, 0);
    }

    /// @notice Send the fees charged so far to the previous accountant
    function distribute() public {
        uint256 _balance = VAULT.balanceOf(address(this));
        if (_balance > 0) require(VAULT.transfer(PREVIOUS_ACCOUNTANT, _balance), "!transfer");
    }

}
