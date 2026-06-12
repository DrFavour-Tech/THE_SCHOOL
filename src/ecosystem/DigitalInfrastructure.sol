// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {EcosystemPillar} from "./EcosystemPillar.sol";

contract DigitalInfrastructure is EcosystemPillar {
    constructor(address _school)
        EcosystemPillar(_school, "Digital Infrastructure", "Cloud computing, AI, networking, software", 2500)
    {}
}
