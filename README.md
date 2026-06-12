# The School

A modular on-chain school ecosystem built with Foundry and Solidity.

## Purpose

This project is designed to prove a fully on-chain school model with:

- anonymous vault donations and treasury flows
- student registration, performance tracking, and approval workflows
- teacher onboarding, salary accounting, and student-driven bonus voting
- modular ecosystem pillars that report impact and share revenue with the school
- a native deflationary token that communicates with the school and grows the ecosystem
- owner-controlled governance, pausing, and secure pull-payment patterns

The architecture is intentionally modular so the school can evolve with new pillars, governance rules, and token flows.

## Architecture

### Core contracts

- `src/TheSchool.sol`
  - Core school contract
  - Handles:
    - student registration + registrar approval workflows
    - teacher registration + student voting that sets `bonusBps`
    - performance score updates and automatic conversion of pillar impact into student scores
    - scholarship distribution (pull-payment balances for graduates)
    - teacher salary accounting (pull-payment `accrued` + retirement vault allocation)
    - ecosystem pillar registration, funding, profit harvesting, and reinvestment
    - receiving token flow callbacks from `SchoolToken`

- `src/SchoolToken.sol`
  - Native ERC20 token for the school ecosystem
  - Deflationary token with configurable burn fee (`feeBps`, owner-set; max enforced by code to `<= 1000`)
  - Notifies the school on each `transfer` / `transferFrom` via `receiveTokenFlow(...)`
  - Initial distribution across ecosystem pillars and the school (see deployment section)


### Ecosystem integration

- `src/ecosystem/ISchoolIntegration.sol`
  - Integration interface for pillars and token flows
  - Supports `receivePillarReport(...)` and `receiveTokenFlow(...)`

- `src/ecosystem/EcosystemPillar.sol`
  - Shared base implementation for ecosystem pillars
  - Allows pillars to record impact, handle funding, and return revenue shares to the school

- `src/ecosystem/*` pillar contracts
  - Ten concrete pillars covering resource acquisition, physical production, digital infrastructure, edtech, finance, logistics, health, creativity, governance, and circularity

### Deployment and scripts

- `script/DeployTheSchool.s.sol`
  - Deploys `TheSchool`, all 10 pillars, registers them, deploys `SchoolToken`, and links it to the school

- `script/deploy.sh`
  - Simple shell script wrapper for deployment using `PRIVATE_KEY` and `RPC_URL`

- `script/run-tests.sh`
  - Runs Foundry tests

## Features

- **Funding / donations** via `donateTokens(amount)` (ERC20 pull; contract credits vault balance).
- **Student registration**: `requestRegistration(name)` + registrar `approveRegistration(student)` / `rejectRegistration(student)`.
- **Teacher onboarding & salary accounting**:
  - `registerTeacher(teacher, baseSalary, shareBps)` (owner)
  - student-driven `voteTeacher(teacher)` updates `bonusBps`
  - `claimSalary()` records accrued salary (pull-payment) and 10% retirement allocation
  - teachers withdraw via `withdrawTeacher()` and `withdrawRetirement()`
- **Performance tracking**:
  - owner can set scores with `setPerformance(student, score)`
  - pillars can report impact; `receivePillarReport(...)` converts `performancePoints` into student `score`
- **Scholarships**:
  - VAULT guardian calls `distributeScholarships(amount)` to credit graduates’ balances (pull-payments)
  - students withdraw with `withdrawScholarship()`
- **Ecosystem pillars** report impact (`recordImpact`) and support funding + profit distribution.
- **Native school token** (`SchoolToken`) with configurable burn fee and notification callbacks to `TheSchool`.
- **Security controls**: pausing (`pause`/`unpause`) + reentrancy guards on key flows.
- **Role-based access** using OpenZeppelin `AccessControl`.


## Build & test

Requirements:

- Foundry installed (`forge`, `cast`)
- `PRIVATE_KEY` and `RPC_URL` for deployment

Commands:

```bash
forge build --force
forge test
```

Run the deployment script:

```bash
export PRIVATE_KEY="0x..."
export RPC_URL="https://your-rpc-provider"
./script/deploy.sh
```

## Deployment behavior

Deployment is performed by `script/DeployTheSchool.s.sol`.

- deploys `TheSchool`
- deploys **10** ecosystem pillars and registers each one with the school
- deploys `SchoolToken` with tiered burn:
  - **small burn**: 1% (smallBurnBps = 100)
  - **large burn**: 3% (largeBurnBps = 300)
  - **large transfer threshold driver**: 10 ether (largeTransferThreshold = 10 ether)

- allocates **60_000 ether** worth of tokens to each pillar (10 × 60_000)
- allocates **400_000 ether** worth of tokens to the school
- calls `school.setSchoolToken(token)` and sets the token on each pillar


## Current status

- Code compiles cleanly with `forge build --force`
- Full test suite passes
- Core school and token interaction flows are implemented and validated

## What still makes this school even better

For a truly complete on-chain school, the next improvements would be:

- full governance and curriculum voting on-chain, not just voting bonus mechanics
- richer pillar revenue distribution and reward settlement flows
- complete test coverage for every pillar contract and each school action
- a frontend or UI layer for student registration, voting, and token interaction
- a treasury management dashboard for donations, profit harvesting, and reinvestment
- audit-ready security hardening for all external calls and state transitions
- optional tokenomics extensions like staking, yield sharing, or subscription mechanics

## Scoring & scholarships (mechanics)

### How pillar impact becomes student score

- Pillars call `TheSchool.receivePillarReport(...)` via `recordImpact(...)`.
- For **students**:
  - `performancePoints += value`
  - if the student is **not yet a graduate**:
    - `score = min(100, performancePoints / 10)`
- Graduation gate (owner): `graduateStudent(student)` requires `score >= 80`.


### How scholarships are distributed

- Only `VAULT_GUARDIAN_ROLE` can call `distributeScholarships(amount)`.
- Scholarships are recorded as pull-payments:
  - credited to `students[student].balance`
  - paid out when the student calls `withdrawScholarship()`
- Distribution formula across graduates:
  - For each graduate with `perfMetric` = (`performancePoints` if > 0 else `score`):
    - **70% performance-weighted**: `amount * 70 * perfMetric / (100 * totalGraduatePerformance)`
    - **30% equal split**: `amount * 30 / (100 * graduateCount)`

## Pillar profits & reinvestment (mechanics)

### Harvesting pillar profit

- `TheSchool.harvestEcosystemProfit(pillar, amount)` calls `IEcosystemPillar.distributeProfit(amount)`.
- In `EcosystemPillar.distributeProfit(amount)`, the pillar transfers only the **school share** back to `TheSchool`:
  - `schoolShare = amount * profitShareBps / 10000`
  - transfers `schoolShare` to `SCHOOL`

### Reinvesting into pillars

- `TheSchool.reinvestEcosystem(amount)` transfers tokens from the school vault to pillars:
  - weighted by each pillar’s `totalImpact()`
  - if `sum(totalImpact) == 0`, it falls back to an equal split across all pillars

## Notes

- `SchoolToken` owner is the deployed `TheSchool` contract, so minting and fee exemption are controlled by the school.
- Pillars rely on callbacks into the school via `ISchoolIntegration`.
- Any future extension should preserve the school’s modular pillar architecture and callback-based integration model.


---

This repository is a polished baseline for an on-chain academy prototype with native token integration, cross-contract pillar communication, and role-based school governance.