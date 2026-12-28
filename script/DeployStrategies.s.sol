// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.23;

import {AprOracle} from "@periphery/AprOracle/AprOracle.sol";
import {CommonReportTrigger} from "@periphery/ReportTrigger/CommonReportTrigger.sol";

import {IStrategyInterface} from "../src/interfaces/IStrategyInterface.sol";

import {PassThroughAccountant} from "../src/periphery/PassThroughAccountant.sol";
import {StrategyFactory} from "../src/StrategyFactory.sol";

import "forge-std/Script.sol";

// ---- Usage ----
// forge script script/DeployStrategies.s.sol:DeployStrategies --verify -g 150 --slow --etherscan-api-key $KEY --rpc-url $RPC_URL --broadcast

contract DeployStrategies is Script {

    address[] public strategies;

    address public constant ASSET = 0x6440f144b7e50D6a8439336510312d2F54beB01D; // BOLD
    address public constant VAULT = 0x9F4330700a36B29952869fac9b33f45EEdd8A3d8; // yBOLD
    address private constant SMS = 0x16388463d60FFE0661Cf7F1f31a7D658aC790ff7; // sms mainnet
    address private constant KEEPER = 0x604e586F17cE106B64185A7a0d2c1Da5bAce711E; // yHaaS mainnet
    address private constant EMERGENCY_ADMIN = 0xe5e2Baf96198c56380dDD5E992D7d1ADa0e989c0; // SAMS mainnet
    address private constant PERFORMANCE_FEE_RECIPIENT = 0x5A74Cb32D36f2f517DB6f7b0A0591e09b22cDE69; // Accountant
    address private constant AUCTION_FACTORY = 0x55B3830B4D85e6868c73f00A2e857e9AdbF89568; // 1.0.5 Auction Factory

    AprOracle private constant APR_ORACLE = AprOracle(0x1981AD9F44F2EA9aDd2dC4AD7D075c102C70aF92);
    address private constant STRATEGY_APR_ORACLE = 0x7a7F1C839cf7807D788Da5276A0174Fc2Bb14409;

    CommonReportTrigger private constant REPORT_TRIGGER =
        CommonReportTrigger(0xf8dF17a35c88AbB25e83C92f9D293B4368b9D52D);
    address private constant STRATEGY_REPORT_TRIGGER = 0xb9F57B62Cbe9463da16E5b75e3B809321a0eA871; // every 3 days

    function run() external {
        uint256 _privateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(_privateKey);

        PassThroughAccountant _accountant = new PassThroughAccountant();

        StrategyFactory _strategyFactory = new StrategyFactory(
            vm.addr(_privateKey), PERFORMANCE_FEE_RECIPIENT, KEEPER, EMERGENCY_ADMIN, AUCTION_FACTORY
        );

        address _wethAddressesRegistry = address(0x20F7C9ad66983F6523a0881d0f82406541417526); // WETH Address Registry
        address _wethStrategy =
            _strategyFactory.newStrategy(_wethAddressesRegistry, ASSET, "Liquity V2 WETH Stability Pool");
        strategies.push(_wethStrategy);

        address _wstethAddressesRegistry = address(0x8d733F7ea7c23Cbea7C613B6eBd845d46d3aAc54); // wstETH Address Registry
        address _wstethStrategy =
            _strategyFactory.newStrategy(_wstethAddressesRegistry, ASSET, "Liquity V2 wstETH Stability Pool");
        strategies.push(_wstethStrategy);

        address _rethAddressesRegistry = address(0x6106046F031a22713697e04C08B330dDaf3e8789); // rETH Address Registry
        address _rethStrategy =
            _strategyFactory.newStrategy(_rethAddressesRegistry, ASSET, "Liquity V2 rETH Stability Pool");
        strategies.push(_rethStrategy);

        for (uint256 i = 0; i < strategies.length; i++) {
            IStrategyInterface strategy = IStrategyInterface(strategies[i]);
            strategy.acceptManagement();
            strategy.setProfitMaxUnlockTime(0 days);
            strategy.setAllowed(VAULT);
            strategy.setPendingManagement(SMS);
            strategy.setPerformanceFee(0);
            require(strategy.performanceFee() == 0, "!fee");
            APR_ORACLE.setOracle(address(strategy), STRATEGY_APR_ORACLE);
            REPORT_TRIGGER.setCustomStrategyTrigger(address(strategy), STRATEGY_REPORT_TRIGGER);
        }

        vm.stopBroadcast();

        console.log("-----------------------------");
        console.log("PassThroughAccountant deployed at: ", address(_accountant));
        console.log("StrategyFactory deployed at: ", address(_strategyFactory));
        console.log("WETH Strategy deployed at: ", _wethStrategy);
        console.log("wstETH Strategy deployed at: ", _wstethStrategy);
        console.log("rETH Strategy deployed at: ", _rethStrategy);
        console.log("-----------------------------");
    }

}
