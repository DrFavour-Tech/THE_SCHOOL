// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IEcosystemPillar} from "./ecosystem/IEcosystemPillar.sol";
import {SchoolToken} from "./SchoolToken.sol";

/**
 * @title  TheSchool
 * @author DrFavour – Capstone Project
 * @notice A reality-based school governed entirely on-chain.
 */

contract TheSchool is Ownable, AccessControl, ReentrancyGuard, Pausable {
    // The school combines Ownable (admin actions) + AccessControl (operational roles).
    bytes32 public constant REGISTRAR_ROLE = keccak256("REGISTRAR_ROLE");
    bytes32 public constant PILLAR_ROLE = keccak256("PILLAR_ROLE");
    bytes32 public constant CURATOR_ROLE = keccak256("CURATOR_ROLE");
    bytes32 public constant VAULT_GUARDIAN_ROLE = keccak256("VAULT_GUARDIAN_ROLE");


    constructor() Ownable(msg.sender) {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(REGISTRAR_ROLE, msg.sender);
        _grantRole(CURATOR_ROLE, msg.sender);
        _grantRole(PILLAR_ROLE, msg.sender);
        _grantRole(VAULT_GUARDIAN_ROLE, msg.sender);
    }

    // Custom errors
    error AlreadyRegistered();
    error NotRegistered();
    error NotStudent();
    error ZeroAmount();
    error InvalidPillar();
    error InsufficientVault();
    error InvalidShareBps();
    error InvalidScore();
    error UnauthorizedPillar();
    error UnauthorizedToken();
    error TokenNotSet();
    error InvalidToken();
    error NotQualified();
    error AlreadyGraduate();

    // Constants
    uint16 public constant MAX_SCORE = 100;

    // State
    struct Student {
        string name;
        bool registered;
        bool isRoyal;
        bool isGraduate;
        bool isAlumina;

        // Class progression model
        // 0..6 for 7 classes total. When currentClass reaches 6 and score>=80 is achieved,
        // the student becomes graduate
        uint8 currentClass;

        uint16 score; // 0-100 score for current class derived from contribution points, used for performance-based rewards
        uint256 contributionPoints; // cumulative contribution points from pillar reports, used for performance-based scholarship distribution

        // Topic units earned in the current class.
        // perfect 7 topic full mark = 100 score. Score is derived from topic units, so we track progress via this counter.
        uint256 topicUnitsInCurrentClass; // used to calculate score and track class completion requirements

        uint256 balance; // earned from school (withdrawable after graduation)

    }

    struct Teacher {
        string name;
        bool registered;
        uint256 baseSalary;
        uint16 shareBps; // portion of vault (basis points)
        uint256 contributionPoints; // cumulative contribution points from pillar reports, used for performance bonus calculation
        uint256 accrued; // bookkeeping of amounts paid
        bool retired;
    }

    struct Alumina {
        string name;
        bool registered;
        uint256 contributionPoints; // cumulative contribution points from pillar reports, used for performance-based rewards
        uint256 balance; // earned from school (withdrawable)
    }

    mapping(address => Student) public students;

    // Active student addresses used for scholarship distribution loops.
    address[] public studentsList;

    mapping(address => Alumina) public aluminas;
    address[] public aluminaList;



    mapping(address => Teacher) public teachers;
    address[] public teachersList;

    // Teacher retirement savings vault
    uint256 public teacherRetirementVault;
    mapping(address => uint256) public teacherRetirementBalance;

    struct RegistrationRequest {
        bool requested;
        string name;
        uint256 requestedAt;
    }

    mapping(address => RegistrationRequest) public registrationRequests;


    mapping(address => bool) public registeredPillar;
    address[] public ecosystemPillars;

    // Events

    event Donation(address indexed donor, uint256 amount); 
    event StudentRegistered(address indexed student);
    event TeacherRegistered(address indexed teacher);
    event PerformanceUpdated(address indexed student, uint16 score);
    event ScholarshipPaid(address indexed student, uint256 amount);
    /// emitted when scholarship is recorded for later withdrawal
    event ScholarshipRecorded(address indexed student, uint256 amount);
    event TeacherSalaryPaid(address indexed teacher, uint256 amount);
    /// emitted when teacher retirement savings are withdrawn
    event TeacherRetirementPaid(address indexed teacher, uint256 amount);
    /// emitted when teacher salary is recorded for later withdrawal
    event TeacherSalaryRecorded(address indexed teacher, uint256 amount);
    event TranscriptUpdated(address indexed person, string note, uint256 reward);
    event CurriculumUpdated(string note, uint256 timestamp);
    event StudentRegistrationRequested(address indexed student, string name);
    event StudentRegistrationApproved(address indexed student);
    event StudentRegistrationRejected(address indexed student);
    event EcosystemPillarRegistered(address indexed pillar, string name, string focus);
    event EcosystemFunded(address indexed pillar, uint256 amount);
    event EcosystemImpactRecorded(address indexed pillar, address indexed actor, string role, uint256 value);
    event EcosystemProfitHarvested(address indexed pillar, uint256 amount);
    event EcosystemReinvested(address indexed pillar, uint256 amount);
    event PillarReportReceived(
        address indexed pillar, address indexed actor, string role, uint256 value, uint256 revenue
    );
    event SchoolTokenSet(address token);
    event TokenFlowReceived(
        address indexed token, address indexed from, address indexed to, uint256 amount, uint256 burned
    );
    // aggregate of all student scores to avoid recomputing in loops
    uint256 public totalScores;
    address public schoolToken;
    uint256 public totalTokenBurned;

    /// @notice Total scholarship amount reserved for already-credited student balances.
    /// @dev This contract follows a “credit first, withdraw later” pattern:
    ///      - when a student’s `balance` increases, we also increment `reservedScholarships`.
    ///      - when the student withdraws, we decrement `reservedScholarships`.
    ///
    ///      This ensures `withdrawScholarship()` cannot fail due to insufficient escrow,
    ///      even though the school can also hold tokens for other purposes.
    uint256 public reservedScholarships;



    /*** Modifiers ***/
    modifier onlyStudent() {
        _onlyStudent();
        _;
    }

    function _onlyStudent() internal view {
        if (!students[msg.sender].registered) revert NotStudent();
    }

    modifier onlyGraduate() {
        _onlyGraduate();
        _;
    }

    function _onlyGraduate() internal view {
        // Withdrawable only for graduates.
        // Alumina is an opt-in state but still based on `isGraduate == true`.
        if (!students[msg.sender].registered || !students[msg.sender].isGraduate) revert NotQualified();

    }

    modifier onlyCompletedClass() {
        _onlyCompletedClass();
        _;
    }

    function _onlyCompletedClass() internal view {
        if (!students[msg.sender].registered || students[msg.sender].currentClass == 0) revert NotQualified();
    }

    modifier onlyTeacher() {
        _onlyTeacher();
        _;
    }

    function _onlyTeacher() internal view {
        if (!teachers[msg.sender].registered) revert NotRegistered();
    }

    function _onlyRetiredTeacher() internal view {
        if (!teachers[msg.sender].registered || !teachers[msg.sender].retired) revert NotQualified();
    }

    modifier onlyRegisteredPillar() {
        _onlyRegisteredPillar();
        _;
    }

    function _onlyRegisteredPillar() internal view {
        if (!registeredPillar[msg.sender]) revert UnauthorizedPillar();
    }

    modifier onlyPillarOrOwner() {
        _onlyPillarOrOwner();
        _;
    }

    function _onlyPillarOrOwner() internal view {
        if (msg.sender != owner() && !hasRole(PILLAR_ROLE, msg.sender)) revert NotRegistered();
    }

    /*** Public actions ***/
    //donors must first swap to schoolToken on a DEX or CEX increasing
    //the token's demand and utility before donating to the school.
    //Donations are recorded on-chain and can be used for transparency, rewards, or governance.
    function donateTokens(uint256 amount) external whenNotPaused nonReentrant {
        if (schoolToken == address(0)) revert TokenNotSet();
        if (amount == 0) revert ZeroAmount();

        bool ok = IERC20(schoolToken).transferFrom(msg.sender, address(this), amount);
        require(ok, "token transfer failed");
        emit Donation(msg.sender, amount);
    }

    // Students request registration; authorized registrars approve entry.
    function requestRegistration(string calldata name) external whenNotPaused {
        if (students[msg.sender].registered) revert AlreadyRegistered();
        if (registrationRequests[msg.sender].requested) revert AlreadyRegistered();
        registrationRequests[msg.sender] =
            RegistrationRequest({requested: true, name: name, requestedAt: block.timestamp});
        emit StudentRegistrationRequested(msg.sender, name);
    }

    function approveRegistration(address student) external onlyRole(REGISTRAR_ROLE) whenNotPaused {
        RegistrationRequest storage request = registrationRequests[student];
        if (!request.requested) revert NotRegistered();

        students[student] = Student({
            name: request.name,
            registered: true,
            isRoyal: true,
            isGraduate: false,
            isAlumina: false,
            currentClass: 0,
            score: 0,
            contributionPoints: 0,
            topicUnitsInCurrentClass: 0,
            balance: 0
        });


        studentsList.push(student);
        delete registrationRequests[student];

        emit StudentRegistrationApproved(student);
        emit StudentRegistered(student);
    }

    function rejectRegistration(address student) external onlyRole(REGISTRAR_ROLE) whenNotPaused {
        RegistrationRequest storage request = registrationRequests[student];
        if (!request.requested) revert NotRegistered();
        delete registrationRequests[student];
        emit StudentRegistrationRejected(student);
    }

    // Owner registers a teacher
    function registerTeacher(address _teacher, uint256 _baseSalary, uint16 _shareBps) external onlyOwner {
        if (_teacher == address(0)) revert NotRegistered();
        if (teachers[_teacher].registered) revert AlreadyRegistered();
        if (_baseSalary == 0) revert ZeroAmount();
        if (_shareBps > 10_000) revert InvalidShareBps();

        teachers[_teacher] = Teacher({
            name: "",
            registered: true,
            baseSalary: _baseSalary,
            shareBps: _shareBps,
            contributionPoints: 0,
            accrued: 0,
            retired: false
        });

        teachersList.push(_teacher);
        emit TeacherRegistered(_teacher);
    }


    // Owner advances graduation.
    // a student completes all 7 classes (currentClass == 6) with score>=80
    // to become graduate + alumina.
    function graduateStudent(address _student) external onlyOwner {
        Student storage st = students[_student];
        if (!st.registered) revert NotStudent();
        if (st.isGraduate) revert AlreadyGraduate();
        if (st.currentClass < 6) revert NotQualified();
        if (st.score < 80) revert NotQualified();

        st.isGraduate = true;
        st.isAlumina = false;

        // NOTE: graduates remain in `studentsList` so scholarship distribution can still find
        // them.
    }

    function acceptAlumina(address _student) external onlyGraduate {
        Student storage st = students[_student];
        if (!st.registered) revert NotStudent();
        if (!st.isGraduate) revert NotQualified();
        if (st.balance > 0) revert NotQualified(); // must have withdrawn all scholarship to become alumina

        st.isAlumina = true;

        aluminas[_student] = Alumina({
            name: st.name,
            registered: true,
            contributionPoints: 0,
            balance: 0
        });
        _removeStudentFromList(_student); // remove from studentsList to stop scholarship distribution and other student-based accounting
        aluminaList.push(_student);
    }


    // Students advance their class when they have completed the topic units for the current class
    // and their total score is >= 80.
    // When reaching the last class (index 6), the student can be graduated via graduateStudent.
    function advanceStudentClass() external whenNotPaused onlyStudent nonReentrant {
        Student storage st = students[msg.sender];
        if (st.isGraduate) revert AlreadyGraduate();
        if (st.score < 80) revert NotQualified();
        if (st.currentClass >= 6) revert NotQualified();

        // Determine if topic unit requirement is met for the current class.
        if (st.topicUnitsInCurrentClass < 7) revert NotQualified();

        uint256 completionCredit = st.contributionPoints / 100; // completion credit model
        if (completionCredit > 0) {
            st.balance += completionCredit;
            reservedScholarships += completionCredit; // escrow to ensure withdrawals won’t fail
        }

            st.currentClass += 1;
        st.score = 0;
        st.topicUnitsInCurrentClass = 0;
    }

    // Repeat a class attempt: student resets their score but keeps currentClass, balance,
    // and already-earned completion credit.
    function repeatStudentClass() external whenNotPaused onlyStudent nonReentrant {
        Student storage st = students[msg.sender];
        if (st.isGraduate) revert AlreadyGraduate();
        // If they already reached the pass threshold, they should advance instead.
        if (st.score >= 80) revert NotQualified();

        uint256 completionCredit = st.contributionPoints / 100;
        if (completionCredit > 0) {
            st.balance += completionCredit;
            reservedScholarships += completionCredit; // escrow backstop
        }

        st.score = 0;
        st.topicUnitsInCurrentClass = 0;
    }





    //Owner retires a teacher but only after all salary has been claimed to ensure retirement vault is properly allocated and can be withdrawn by the teacher.

    function retireTeacher(address _teacher) external onlyOwner {
        if (!teachers[_teacher].registered) revert NotRegistered();
        if (teachers[_teacher].retired) revert NotQualified();

        if (teachers[_teacher].accrued > 0) revert NotQualified();

        _removeTeacherFromList(_teacher);
        teachers[_teacher].retired = true;
    }

    // Pillars report real-world impact; school can choose to reward with extra scholarship from the vault (pull pattern: credit first, withdrawal later).
    function distributeScholarships(uint256 _amount) external onlyRole(VAULT_GUARDIAN_ROLE) nonReentrant {
        // Credits scholarship balances to graduates based on a mixed model:
        // - 70% weighted by student contribution performance
        // - 30% equal split across enrolled graduates
        //
        // Key escrow invariant:
        // - The function checks that there is enough unreserved token balance to cover `_amount`.
        // - It then credits `Student.balance` and increments `reservedScholarships`.
        // - Withdraw is only possible for graduates.

        if (schoolToken == address(0)) revert TokenNotSet();
        if (_amount == 0) revert ZeroAmount();
        // Scholarship distribution model:
        uint256 vault = IERC20(schoolToken).balanceOf(address(this));

        uint256 unreserved = vault - reservedScholarships;
        // reserve credit is based on actual credited shares (rounding-safe),
        // so require enough unreserved to cover the requested maximum.
        if (unreserved < _amount) revert InsufficientVault();

        uint256 completedClassCount = 0;
        uint256 totalCompletedPerformance = 0;

        // Only distribute to the withdrawable set (graduates).
        for (uint256 i = 0; i < studentsList.length; i++) {
            address s = studentsList[i];
            Student storage st = students[s];
            if (!st.registered || !st.isGraduate) continue;

            completedClassCount++;

            // Stored metric that survives class progression resets.
            uint256 perfMetric = st.contributionPoints;
            totalCompletedPerformance += perfMetric;
        }

        if (completedClassCount == 0) revert InvalidScore();

        uint256 totalCredited = 0;

        for (uint256 i = 0; i < studentsList.length; i++) {
            address s = studentsList[i];
            Student storage st = students[s];
            if (!st.registered || !st.isGraduate) continue;

            uint256 perfMetric = st.contributionPoints;
            uint256 share;

            if (perfMetric > 0 && totalCompletedPerformance > 0) {
                uint256 perfShare = (_amount * 70 * perfMetric) / (100 * totalCompletedPerformance);
                uint256 equalShare = (_amount * 30) / (100 * completedClassCount);
                share = perfShare + equalShare;
            } else {
                // If performance metrics are zero across the cohort,
                // fall back to equal distribution of the 30% equal-share portion.
                share = (_amount * 30) / (100 * completedClassCount);
            }

            if (share > 0) {
                st.balance += share;
                totalCredited += share;
                emit ScholarshipRecorded(s, share);
            }
        }

        // Single source of truth: reservedScholarships tracks credited-but-unwithdrawn student balances.
        reservedScholarships += totalCredited;

        // If all shares rounded to zero, do not reserve.
        // (The function will still have credited nothing.)
    }



    // Teacher claims salary; calculated from base + vault share + performance-based bonus
    /// @notice Record teacher salary for later withdrawal (pull pattern). Teachers call `withdrawTeacher()`.
    /// @dev This function only updates accounting. Actual token transfers happen in `withdrawTeacher()`.
    function claimSalary() external nonReentrant whenNotPaused onlyTeacher {
        // Pull-payment accounting: we record amounts here; transfers happen in withdraw*().
        Teacher storage t = teachers[msg.sender];


        if (schoolToken == address(0)) revert TokenNotSet();
        uint256 vault = IERC20(schoolToken).balanceOf(address(this));
        uint256 vaultShare = (vault * uint256(t.shareBps)) / 10000;

        // Bonus now tied to teacher contribution and vault percentage
        uint256 totalTeacherContribution = 0;
        for (uint256 i = 0; i < teachersList.length; i++) {
            totalTeacherContribution += teachers[teachersList[i]].contributionPoints;
        }

        uint256 contributionBonus = 0;
        if (totalTeacherContribution > 0) {
            // Contribution bonus is based only on teacher's contributionPoints.
            // (Teacher contributionPoints are accumulated the same way students' are.)
            contributionBonus = (vault * t.contributionPoints) / (totalTeacherContribution * 100);
        }

        uint256 pay = t.baseSalary + vaultShare + contributionBonus;

        if (pay == 0) revert ZeroAmount();

        // Allocate portion to retirement vault (10% of total pay)
        uint256 retirementAllocation = (pay * 10) / 100;
        teacherRetirementVault += retirementAllocation;
        teacherRetirementBalance[msg.sender] += retirementAllocation;

        // Record remaining as accrued salary
        t.accrued += (pay - retirementAllocation);
        emit TeacherSalaryRecorded(msg.sender, pay);
    }

    /// @notice Withdraw accumulated scholarship balance.
    /// Only graduates can withdraw (even if others can be credited).
    function withdrawScholarship() external nonReentrant onlyGraduate {
        if (schoolToken == address(0)) revert TokenNotSet();
        uint256 amt = students[msg.sender].balance;
        if (amt == 0) revert ZeroAmount();
        students[msg.sender].balance = 0;

        // Release reserved scholarship funds.
        if (reservedScholarships < amt) revert InsufficientVault();
        reservedScholarships -= amt;

        bool ok = IERC20(schoolToken).transfer(msg.sender, amt);

        require(ok, "withdraw failed");
        emit ScholarshipPaid(msg.sender, amt);
    }

    function withdrawAluminaReward() external nonReentrant {
        if (schoolToken == address(0)) revert TokenNotSet();
        if (!aluminas[msg.sender].registered) revert NotRegistered();
        uint256 amt = aluminas[msg.sender].balance;
        if (amt == 0) revert ZeroAmount();
        aluminas[msg.sender].balance = 0;

        if (reservedScholarships < amt) revert InsufficientVault();
        reservedScholarships -= amt;

        bool ok = IERC20(schoolToken).transfer(msg.sender, amt);
        require(ok, "withdraw failed");
        emit ScholarshipPaid(msg.sender, amt);
    }

    /// @notice Withdraw accumulated teacher accrued salary
    function withdrawTeacher() external nonReentrant onlyTeacher {
        if (schoolToken == address(0)) revert TokenNotSet();
        Teacher storage t = teachers[msg.sender];
        uint256 amt = t.accrued;
        if (amt == 0) revert ZeroAmount();
        t.accrued = 0;
        bool ok = IERC20(schoolToken).transfer(msg.sender, amt);
        require(ok, "withdraw failed");
        emit TeacherSalaryPaid(msg.sender, amt);
    }

    /// @notice Withdraw teacher retirement savings
    function withdrawRetirement() external nonReentrant {
        _onlyRetiredTeacher();

        if (schoolToken == address(0)) revert TokenNotSet();
        uint256 amt = teacherRetirementBalance[msg.sender];
        if (amt == 0) revert ZeroAmount();
        teacherRetirementBalance[msg.sender] = 0;
        teacherRetirementVault -= amt;
        bool ok = IERC20(schoolToken).transfer(msg.sender, amt);
        require(ok, "withdraw failed");
        emit TeacherRetirementPaid(msg.sender, amt);
    }

    // Record a student's or teacher's contibution with it's associated reward (if any). Emits a transcript entry for on-chain record of their work and impact.
    function recordWork(address _person, string calldata _note, uint256 _reward) external onlyOwner nonReentrant {
        if (schoolToken == address(0)) revert TokenNotSet();

        if (_reward > 0) {
            uint256 vault = IERC20(schoolToken).balanceOf(address(this));
            if (vault < _reward) revert InsufficientVault();

            if (students[_person].registered) {
                students[_person].balance += _reward;
                reservedScholarships += _reward;
                emit ScholarshipRecorded(_person, _reward);
            } else if (aluminas[_person].registered) {
                aluminas[_person].balance += _reward;
                reservedScholarships += _reward;
                emit ScholarshipRecorded(_person, _reward);
            } else if (teachers[_person].registered) {
                teachers[_person].accrued += _reward;
                emit TeacherSalaryRecorded(_person, _reward);
            } else {
                bool ok = IERC20(schoolToken).transfer(_person, _reward);
                require(ok, "transfer failed");
            }
        }

        emit TranscriptUpdated(_person, _note, _reward);
    }

    // Feed breakthroughs/failures into the curriculum (emits with timestamp)
    function updateCurriculum(string calldata _note) external onlyRole(CURATOR_ROLE) {
        emit CurriculumUpdated(_note, block.timestamp);
    }

    // Owner can pause/unpause contract
    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    function _removeStudentFromList(address _student) internal {
        uint256 len = studentsList.length;
        for (uint256 i = 0; i < len; i++) {
            if (studentsList[i] == _student) {
                // swap with last and pop
                if (i != len - 1) {
                    studentsList[i] = studentsList[len - 1];
                }
                studentsList.pop();
                return;
            }
        }
    }

    function _removeTeacherFromList(address _teacher) internal {
        uint256 len = teachersList.length;
        for (uint256 i = 0; i < len; i++) {
            if (teachersList[i] == _teacher) {
                if (i != len - 1) {
                    teachersList[i] = teachersList[len - 1];
                }
                teachersList.pop();
                return;
            }
        }
    }

    // View helpers
    function vaultBalance() external view returns (uint256) {
        if (schoolToken == address(0)) {
            return 0;
        }
        return IERC20(schoolToken).balanceOf(address(this));
    }

    function studentCount() external view returns (uint256) {
        return studentsList.length;
    }

    function teacherCount() external view returns (uint256) {
        return teachersList.length;
    }

    function aluminaCount() external view returns (uint256) {
        return aluminaList.length;
    }

    // Allow owner to deposit ecosystem profits explicitly (optional)
    function depositEcosystemProfits(uint256 amount) external onlyOwner whenNotPaused {
        if (schoolToken == address(0)) revert TokenNotSet();
        if (amount == 0) revert ZeroAmount();

        bool ok = IERC20(schoolToken).transferFrom(msg.sender, address(this), amount);
        require(ok, "token transfer failed");
        emit Donation(msg.sender, amount);
    }

    function registerEcosystemPillar(address _pillar) external onlyOwner {
        if (_pillar == address(0)) revert InvalidPillar();
        if (registeredPillar[_pillar]) revert AlreadyRegistered();
        if (IEcosystemPillar(_pillar).school() != address(this)) revert NotRegistered();

        registeredPillar[_pillar] = true;
        ecosystemPillars.push(_pillar);
        _grantRole(PILLAR_ROLE, _pillar);

        if (schoolToken != address(0)) {
            IEcosystemPillar(_pillar).setSchoolToken(schoolToken);
        }

        emit EcosystemPillarRegistered(
            _pillar, IEcosystemPillar(_pillar).pillarName(), IEcosystemPillar(_pillar).focus()
        );
    }

    function fundEcosystemPillar(address _pillar, uint256 _amount) external onlyOwner whenNotPaused {
        if (schoolToken == address(0)) revert TokenNotSet();
        if (!registeredPillar[_pillar]) revert NotRegistered();
        if (_amount == 0) revert ZeroAmount();

        bool ok = IERC20(schoolToken).transfer(_pillar, _amount);
        require(ok, "fund transfer failed");
        IEcosystemPillar(_pillar).fund(_amount);
        emit EcosystemFunded(_pillar, _amount);
    }

    function recordEcosystemImpact(address _pillar, address _actor, string calldata _role, uint256 _value)
        external
        whenNotPaused
        onlyPillarOrOwner
    {
        if (!registeredPillar[_pillar]) revert NotRegistered();
        IEcosystemPillar(_pillar).recordImpact(_actor, _role, _value);
        emit EcosystemImpactRecorded(_pillar, _actor, _role, _value);
    }

    function receivePillarReport(
        address _pillar,
        address _actor,
        string calldata _role,
        uint256 _value,
        uint256 _revenue
    ) external onlyRegisteredPillar {
        // This is the entrypoint for pillars to report “real-world impact”.
        if (students[_actor].registered) {
            // Graduated students stop earning new contribution credit.
            // Alumina may continue contributing after they opt-in.
            Student storage st = students[_actor];
            if (st.isGraduate && !st.isAlumina) revert NotQualified();

            // Add contribution points to the student’s record, which can be used for performance-based rewards and tracked on the transcript.
            st.contributionPoints += _value;
            st.balance += _revenue;
            reservedScholarships += _revenue; // escrow to ensure withdrawals won’t fail

            // Score for the current class increases proportionally with contribution value.

            // Alignment rule: 100 contribution value => +MAX_SCORE score.
            // scoreInc = (_value * MAX_SCORE) / 100
            uint256 scoreInc = (_value * MAX_SCORE) / 100;

            // Keep per-class progress in sync with score.
            // where MAX_SCORE <= 100, therefore scoreInc <= 100.
            // The cast to uint16 is safe because the value will never exceed 100.
            uint16 nextScore = students[_actor].score + uint16(scoreInc);
            if (nextScore > MAX_SCORE) nextScore = MAX_SCORE;

            students[_actor].score = nextScore;
            students[_actor].topicUnitsInCurrentClass = nextScore;
            emit PerformanceUpdated(_actor, nextScore);
            emit ScholarshipRecorded(_actor, _revenue);
        } else if (aluminas[_actor].registered) {
            // Alumina continue earning contribution credit and rewards.
            aluminas[_actor].contributionPoints += _value;
            aluminas[_actor].balance += _revenue;
            reservedScholarships += _revenue; // escrow to ensure withdrawals won’t fail
            emit ScholarshipRecorded(_actor, _revenue);

        } else if (teachers[_actor].registered) {
            // Retired teachers stop contributing.
            if (teachers[_actor].retired) revert NotQualified();
            teachers[_actor].contributionPoints += _value;
            teachers[_actor].accrued += _revenue;
            emit TeacherSalaryRecorded(_actor, _revenue);
        }
        emit PillarReportReceived(_pillar, _actor, _role, _value, _revenue);
    }

    function setSchoolToken(address _token) external onlyOwner whenNotPaused {
        if (_token == address(0)) revert InvalidToken();
        schoolToken = _token;

        SchoolToken(_token).setFeeExempt(address(this), true);
        for (uint256 i = 0; i < ecosystemPillars.length; i++) {
            address pillar = ecosystemPillars[i];
            IEcosystemPillar(pillar).setSchoolToken(_token);
        }

        emit SchoolTokenSet(_token);
    }

    function mintSchoolToken(address _recipient, uint256 _amount) external onlyOwner whenNotPaused {
        if (schoolToken == address(0)) revert TokenNotSet();
        SchoolToken(schoolToken).mint(_recipient, _amount);
    }

    modifier onlySchoolToken() {
        _onlySchoolToken();
        _;
    }

    function _onlySchoolToken() internal view {
        if (msg.sender != schoolToken) revert UnauthorizedToken();
    }

    function receiveTokenFlow(address _token, address _from, address _to, uint256 _amount, uint256 _burned)
        external
        onlySchoolToken
        whenNotPaused
    {
        // NOTE ON “GROSS VS NET”:
        // `SchoolToken` is deflationary: it may burn `burned` on each transfer.
        // The value passed as `_amount` is whatever `SchoolToken` forwards as the “net amount” after burn
        // (i.e., the amount that actually reaches the recipient).
        //
        // `_burned` is accumulated here for transparency/auditing.
        //
        // In this repository, the rest of the school logic does not currently use `_amount` for any
        // strict balance conservation invariant—so callers should treat this event as informational.
        totalTokenBurned += _burned;
        emit TokenFlowReceived(_token, _from, _to, _amount, _burned);
    }

    function harvestEcosystemProfit(address _pillar, uint256 _amount)
        external
        onlyRole(VAULT_GUARDIAN_ROLE)
        whenNotPaused
    {
        if (!registeredPillar[_pillar]) revert NotRegistered();
        IEcosystemPillar(_pillar).distributeProfit(_amount);
        emit EcosystemProfitHarvested(_pillar, _amount);
    }

    function reinvestEcosystem(uint256 _amount) external onlyRole(VAULT_GUARDIAN_ROLE) whenNotPaused {
        if (schoolToken == address(0)) revert TokenNotSet();
        if (_amount == 0) revert ZeroAmount();
        uint256 vault = IERC20(schoolToken).balanceOf(address(this));
        if (vault < _amount) revert InsufficientVault();

        uint256 count = ecosystemPillars.length;
        if (count == 0) revert NotRegistered();

        uint256 totalImpactSum = 0;
        for (uint256 i = 0; i < count; i++) {
            totalImpactSum += IEcosystemPillar(ecosystemPillars[i]).totalImpact();
        }

        if (totalImpactSum == 0) {
            uint256 share = _amount / count;
            uint256 remainder = _amount;
            for (uint256 i = 0; i < count; i++) {
                uint256 send = (i == count - 1) ? remainder : share;
                remainder -= send;
                address pillar = ecosystemPillars[i];
                bool ok = IERC20(schoolToken).transfer(pillar, send);
                require(ok, "reinvest failed");
                emit EcosystemReinvested(pillar, send);
            }
            return;
        }

        uint256 remaining = _amount;
        for (uint256 i = 0; i < count; i++) {
            address pillar = ecosystemPillars[i];
            uint256 impact = IEcosystemPillar(pillar).totalImpact();
            uint256 send = (_amount * impact) / totalImpactSum;
            if (i == count - 1) {
                send = remaining;
            } else {
                remaining -= send;
            }
            if (send > 0) {
                bool ok = IERC20(schoolToken).transfer(pillar, send);
                require(ok, "reinvest failed");
                emit EcosystemReinvested(pillar, send);
            }
        }
    }

    function ecosystemPillarCount() external view returns (uint256) {
        return ecosystemPillars.length;
    }

    function getEcosystemPillars() external view returns (address[] memory) {
        return ecosystemPillars;
    }
}
