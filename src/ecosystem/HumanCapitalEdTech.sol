// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {EcosystemPillar} from "./EcosystemPillar.sol";

contract HumanCapitalEdTech is EcosystemPillar {
    constructor(address _school)
        EcosystemPillar(_school, "Human Capital & EdTech", "Schools, coaching, vocational training, HR", 2500)
    {}
}
