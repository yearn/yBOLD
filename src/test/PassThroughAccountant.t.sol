// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.18;

import {IVault} from "@yearn-vaults/interfaces/IVault.sol";

import {PassThroughAccountant} from "../periphery/PassThroughAccountant.sol";

import {IStrategyInterface, ERC20, Setup} from "./utils/Setup.sol";

contract PassThroughAccountantTest is Setup {

    PassThroughAccountant public accountant;

    address public constant SMS = 0x16388463d60FFE0661Cf7F1f31a7D658aC790ff7;
    address public constant TKS = 0x604e586F17cE106B64185A7a0d2c1Da5bAce711E;
    address public constant TIMELOCK = 0x88Ba032be87d5EF1fbE87336B7090767F367BF73;

    IVault public constant VAULT = IVault(0x9F4330700a36B29952869fac9b33f45EEdd8A3d8); // yBOLD
    IStrategyInterface public constant STAKER = IStrategyInterface(0x23346B04a7f55b8760E5860AA5A77383D63491cD); // ysyBOLD
    IStrategyInterface public constant SP_STRATEGY = IStrategyInterface(0xd5C19ca24191419dF37273BfC37B0C47D61f14dB); // WETH SP Strategy

    function setUp() public override {
        uint256 _blockNumber = 26_720_000; // Caching for faster tests
        vm.selectFork(vm.createFork(vm.envString("ETH_RPC_URL"), _blockNumber));

        _setTokenAddrs();
        asset = ERC20(tokenAddrs["BOLD"]);

        // Swap the accountant and remove the module that closes deposits after a loss
        accountant = new PassThroughAccountant();
        vm.prank(TIMELOCK);
        VAULT.set_accountant(address(accountant));
        vm.prank(SMS);
        VAULT.set_deposit_limit_module(address(0), false);

        // Start with nothing left to book or collect
        vm.startPrank(TKS);
        VAULT.process_report(address(SP_STRATEGY));
        accountant.distribute();
        STAKER.report();
        vm.stopPrank();
    }

    function test_gain(
        uint256 _amount
    ) public {
        _amount = bound(_amount, 1 ether, 1_000_000 ether);

        uint256 _gain = earn(_amount);

        assertGe(_gain, _amount, "!gain");
        assertEq(VAULT.pricePerShare(), 1 ether, "!pps");
        assertEq(VAULT.balanceOf(address(accountant)), _gain, "!fees");
        checkStakerCollects(_gain);
    }

    function test_gainAfterLoss(
        uint256 _lossBps,
        uint256 _amount
    ) public {
        _amount = bound(_amount, 1 ether, 1_000_000 ether);

        lose(_lossBps);
        uint256 _pps = VAULT.pricePerShare();

        uint256 _gain = earn(_amount);

        // The price stays where it is, and the gain is charged in full
        uint256 _fees = VAULT.balanceOf(address(accountant));
        assertApproxEqAbs(VAULT.pricePerShare(), _pps, 1, "!pps");
        assertApproxEqAbs(VAULT.convertToAssets(_fees), _gain, 1, "!fees");
        checkStakerCollects(_fees);
    }

    function test_depositAndRedeemAfterLoss(
        uint256 _lossBps,
        uint256 _amount
    ) public {
        _amount = bound(_amount, 1 ether, maxFuzzAmount);

        lose(_lossBps);

        mintAndDepositIntoStrategy(IStrategyInterface(address(VAULT)), user, _amount);
        uint256 _shares = VAULT.balanceOf(user);
        assertGt(_shares, _amount, "!shares");

        vm.prank(user);
        VAULT.redeem(_shares, user, user);
        assertApproxEqRel(asset.balanceOf(user), _amount, 1e9, "!redeem"); // 1e9 is 0.0000001%
    }

    function test_topUpAfterLoss(
        uint256 _lossBps
    ) public {
        lose(_lossBps);

        // BOLD sent straight to the vault isn't charged, so it brings the price back
        airdrop(asset, address(VAULT), VAULT.totalSupply() - VAULT.totalAssets());
        vm.prank(SMS);
        VAULT.process_report(address(VAULT));

        assertEq(VAULT.pricePerShare(), 1 ether, "!pps");
        assertEq(VAULT.balanceOf(address(accountant)), 0, "!fees");
    }

    function test_report_notVault(
        address _caller
    ) public {
        vm.assume(_caller != address(VAULT));
        vm.prank(_caller);
        vm.expectRevert("!vault");
        accountant.report(address(SP_STRATEGY), 1 ether, 0);
    }

    // Take away part of the vault's position in the strategy, and book the loss
    function lose(
        uint256 _lossBps
    ) internal {
        _lossBps = bound(_lossBps, 1, 9_000);
        vm.startPrank(address(VAULT));
        SP_STRATEGY.transfer(address(420), SP_STRATEGY.balanceOf(address(VAULT)) * _lossBps / MAX_BPS);
        vm.stopPrank();

        vm.prank(TKS);
        VAULT.process_report(address(SP_STRATEGY));
        assertLt(VAULT.pricePerShare(), 1 ether, "!loss");
        assertEq(VAULT.maxDeposit(user), type(uint256).max, "!maxDeposit");
    }

    // Earn in the strategy, and book the vault's part of the gain
    function earn(
        uint256 _amount
    ) internal returns (uint256 _gain) {
        airdrop(asset, address(SP_STRATEGY), _amount);
        vm.startPrank(TKS);
        SP_STRATEGY.report();
        (_gain,) = VAULT.process_report(address(SP_STRATEGY));
        vm.stopPrank();
        assertGt(_gain, 0, "!gain");
    }

    // The next process report passes the fees on, and ysyBOLD's report collects them
    function checkStakerCollects(
        uint256 _fees
    ) internal {
        uint256 _balanceBefore = VAULT.balanceOf(address(STAKER));

        vm.startPrank(TKS);
        VAULT.process_report(address(SP_STRATEGY));
        assertEq(VAULT.balanceOf(address(accountant)), 0, "!distribute");
        (uint256 _profit,) = STAKER.report();
        vm.stopPrank();

        assertEq(_profit, _fees, "!profit");
        assertEq(VAULT.balanceOf(address(STAKER)), _balanceBefore + _fees, "!staker");
    }

}
