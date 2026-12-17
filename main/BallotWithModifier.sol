// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

/// @notice Public classroom ballot. Each registered address has one vote.
/// @dev No delegation, secret ballots, or vote payments. Gas is paid normally.
contract BallotWithModifier {
    struct Voter {
        bool registered;
        bool voted;
        uint256 proposalId;
    }

    struct Proposal {
        string name;
        uint256 voteCount;
    }

    address public immutable chairperson;
    mapping(address => Voter) public voters;
    Proposal[] public proposals;
    uint256 public totalVotes;

    enum Stage { Registration, Voting, Closed }
    Stage public stage = Stage.Registration;

    event VoterRegistered(address indexed voter);
    event VoteCast(address indexed voter, uint256 indexed proposalId);
    event StageChanged(Stage indexed stage);

    constructor(string[] memory names) {
        require(names.length >= 2 && names.length <= 10, "Use 2 to 10 proposals");
        chairperson = msg.sender;
        for (uint256 i = 0; i < names.length; ++i) {
            require(bytes(names[i]).length > 0, "Empty proposal name");
            proposals.push(Proposal(names[i], 0));
        }
        // The chairperson must also be registered to vote. There is no extra weight.
    }

    modifier onlyChairperson() {
        require(msg.sender == chairperson, "Only chairperson");
        _;
    }

    modifier atStage(Stage expected) {
        require(stage == expected, "Wrong stage");
        _;
    }

    function register(address voter) external onlyChairperson atStage(Stage.Registration) {
        require(voter != address(0), "Zero address");
        require(!voters[voter].registered, "Already registered");
        voters[voter].registered = true;
        emit VoterRegistered(voter);
    }

    function startVoting() external onlyChairperson atStage(Stage.Registration) {
        stage = Stage.Voting;
        emit StageChanged(stage);
    }

    function vote(uint256 proposalId) external atStage(Stage.Voting) {
        Voter storage voter = voters[msg.sender];
        require(voter.registered, "Not registered");
        require(!voter.voted, "Already voted");
        require(proposalId < proposals.length, "Invalid proposal");
        voter.voted = true;
        voter.proposalId = proposalId;
        proposals[proposalId].voteCount += 1;
        totalVotes += 1;
        emit VoteCast(msg.sender, proposalId);
    }

    function closeVoting() external onlyChairperson atStage(Stage.Voting) {
        stage = Stage.Closed;
        emit StageChanged(stage);
    }

    function getProposals() external view returns (Proposal[] memory) {
        return proposals;
    }

    function proposalCount() external view returns (uint256) {
        return proposals.length;
    }

    /// @notice Return all leaders. Empty winnerIds means no votes were cast.
    /// @dev Basic returns current leaders. Staged variants require Closed.
    function result() external view atStage(Stage.Closed) returns (
        bool hasVotes, uint256 highestVotes, uint256[] memory winnerIds
    ) {
        if (totalVotes == 0) return (false, 0, new uint256[](0));
        // Constructor bounds the proposal count at 10.
        for (uint256 i = 0; i < proposals.length; ++i) {
            if (proposals[i].voteCount > highestVotes) {
                highestVotes = proposals[i].voteCount;
            }
        }
        uint256 winnersCount;
        for (uint256 i = 0; i < proposals.length; ++i) {
            if (proposals[i].voteCount == highestVotes) ++winnersCount;
        }
        winnerIds = new uint256[](winnersCount);
        uint256 next;
        for (uint256 i = 0; i < proposals.length; ++i) {
            if (proposals[i].voteCount == highestVotes) winnerIds[next++] = i;
        }
        return (true, highestVotes, winnerIds);
    }
}
