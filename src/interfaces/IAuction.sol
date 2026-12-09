// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.23;

interface IAuction {

    function auctionLength() external view returns (uint256);
    function available(
        address _token
    ) external view returns (uint256);
    function isActive(
        address _token
    ) external view returns (bool);
    function kicked(
        address _token
    ) external view returns (uint256);
    function price(
        address _from
    ) external view returns (uint256);
    function minimumPrice() external view returns (uint256);
    function startingPrice() external view returns (uint256);
    function stepDuration() external view returns (uint256);
    function stepDecayRate() external view returns (uint256);
    function kick(
        address _token
    ) external returns (uint256);
    function setGovernanceOnlyKick(
        bool _governanceOnlyKick
    ) external;
    function setMinimumPrice(
        uint256 _minimumPrice
    ) external;
    function setStartingPrice(
        uint256 _startingPrice
    ) external;
    function setStepDuration(
        uint256 _stepDuration
    ) external;
    function setStepDecayRate(
        uint256 _stepDecayRate
    ) external;
    function enable(
        address _from
    ) external;
    function settle(
        address _token
    ) external;
    function sweep(
        address _token
    ) external;

}
