// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.23;

import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IVault} from "@yearn-vaults/interfaces/IVault.sol";

/// @title PassThroughAccountant
/// @notice Charges all of yBOLD's profit as fees for ysyBOLD, also after a loss.
///         Profit never covers a loss, so a loss lowers yBOLD's price per share for good
contract PassThroughAccountant {

    using SafeERC20 for IVault;

    /// @notice yBOLD
    IVault public constant VAULT = IVault(0x9F4330700a36B29952869fac9b33f45EEdd8A3d8);

    /// @notice The accountant that ysyBOLD collects its yield from
    address public constant PREVIOUS_ACCOUNTANT = 0x53acEBB9470Cfc9D231075154f5dcF1586A4c6fa;

    /// @notice Called by the vault when it processes a report
    /// @dev The vault mints the fees after this call, so the next call passes them on.
    ///      Anyone can call this, all it does is move fees to the previous accountant
    /// @param _gain Amount of the gain, if any
    /// @return Amount to charge
    /// @return Amount to refund, always 0
    function report(
        address, /*_strategy*/
        uint256 _gain,
        uint256 /*_loss*/
    ) external returns (uint256, uint256) {
        VAULT.safeTransfer(PREVIOUS_ACCOUNTANT, VAULT.balanceOf(address(this)));
        return (_gain, 0);
    }

}
