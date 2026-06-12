// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {EcosystemPillar} from "./EcosystemPillar.sol";

contract CreativeIntellectual is EcosystemPillar {
    constructor(address _school)
        EcosystemPillar(_school, "Creative & Intellectual", "Media, design, arts, R&D, patenting", 2500)
    {}
}
