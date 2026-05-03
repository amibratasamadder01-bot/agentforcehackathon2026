/**
 * ClaimCreator
 * Invocable Apex class to create a Claim and its ClaimParticipant in a single
 * transaction.
 *
 * ── Objects ──────────────────────────────────────────────────────────────────
 *   Claim            : AccountId, Name, ClaimReason, ClaimType,
 *                      FnolChannel, Severity, EstimatedAmount
 *   ClaimParticipant : ClaimId, ParticipantAccountId, Roles
 *
 * ── Field defaults (auto-populated, never shown to user) ─────────────────────
 *   Claim.FnolChannel            → 'Chatbot'
 *   Claim.ClaimType              → 'Warranty Claim'
 *   ClaimParticipant.Roles       → 'Claimee'
 *   ClaimParticipant.ClaimId     → Id of the Claim just created
 *   ClaimParticipant.ParticipantAccountId → same AccountId as the Claim
 *
 * ── Fields collected from user ───────────────────────────────────────────────
 *   Severity        → picklist : High | Medium | Low
 *   Name            → Claim Number (free text)
 *   AccountId       → Salesforce Record Id of the Account
 *   ClaimReason     → free text
 *   EstimatedAmount → currency (⚠ verify API name exists in your org)
 *
 * ── Pattern ──────────────────────────────────────────────────────────────────
 *   List<ClaimRequest> → List<ClaimResponse>  (one element per Flow interview)
 *   ClaimParticipant is inserted in the same call; its Id is returned alongside
 *   the Claim Id so the Flow has both available for downstream steps.
 * ─────────────────────────────────────────────────────────────────────────────
 */
public class ClaimCreator {

    // ─── Input Wrapper ────────────────────────────────────────────────────────

    public class ClaimRequest {

        @InvocableVariable(label='Claim Number'
            description='Unique claim number — maps to the Name field on Claim'
            required=true)
        public String claimNumber;

        @InvocableVariable(label='Account Id'
            description='Salesforce Record Id of the Account linked to this claim. Also used as ParticipantAccountId on the ClaimParticipant.'
            required=true)
        public String accountId;

        @InvocableVariable(label='Claim Reason'
            description='Reason for raising the claim as described by the customer'
            required=true)
        public String claimReason;

        @InvocableVariable(label='Severity'
            description='Severity of the claim: High, Medium, or Low'
            required=true)
        public String severity;

        @InvocableVariable(label='Estimated Amount'
            description='Estimated monetary value of the claim (currency). Verify API name EstimatedAmount exists in your org.'
            required=false)
        public Decimal estimatedAmount;

        // ── Auto-populated — set internally, not collected from user ──────────
        // Claim.FnolChannel          → 'Chatbot'
        // Claim.ClaimType            → 'Warranty Claim'
        // ClaimParticipant.Roles     → 'Claimee'
    }

    // ─── Output Wrapper ───────────────────────────────────────────────────────

    public class ClaimResponse {

        @InvocableVariable(label='Claim Record Id'
            description='Salesforce Record Id of the newly created Claim')
        public String claimId;

        @InvocableVariable(label='Claim Number'
            description='Name / Claim Number of the created Claim record')
        public String claimNumber;

        @InvocableVariable(label='Claim Participant Record Id'
            description='Salesforce Record Id of the ClaimParticipant created for this Claim')
        public String claimParticipantId;

        @InvocableVariable(label='Status'
            description='Success, or an error message if Claim or ClaimParticipant creation failed')
        public String status;
    }

    // ─── Invocable Method ─────────────────────────────────────────────────────

    @InvocableMethod(
        label='Create Claim and Participant'
        description='Creates a Claim record (FnolChannel=Chatbot, ClaimType=Warranty Claim) and a linked ClaimParticipant (Roles=Claimee) in a single transaction. Returns both record Ids.'
    )
    public static List<ClaimResponse> createClaim(List<ClaimRequest> requests) {

        List<ClaimResponse> responses = new List<ClaimResponse>();

        if (requests == null || requests.isEmpty()) {
            return responses;
        }

        // ── Step 1: Build and insert Claims ───────────────────────────────────
        List<Claim> claimsToInsert = new List<Claim>();
        for (ClaimRequest req : requests) {
            claimsToInsert.add(new Claim(
                Name            = req.claimNumber,
                AccountId       = req.accountId,
                ClaimReason     = req.claimReason,
                Severity        = req.severity,
                FnolChannel     = 'Chatbot',
                ClaimType       = 'Warranty Claim',
                Status 			= 'Submitted',
                EstimatedAmount = req.estimatedAmount   // ⚠ verify API name in your org
            ));
        }

        Database.SaveResult[] claimSaveResults = Database.insert(claimsToInsert, false);

        // ── Step 2: Build ClaimParticipants only for successfully created Claims
        List<ClaimParticipant> participantsToInsert = new List<ClaimParticipant>();

        // Track which response index maps to which participant slot
        // so we can write the participant Id back to the correct response
        Map<Integer, Integer> responseIndexToParticipantIndex = new Map<Integer, Integer>();

        for (Integer i = 0; i < claimSaveResults.size(); i++) {
            Database.SaveResult sr  = claimSaveResults[i];
            ClaimRequest        src = requests[i];
            ClaimResponse       res = new ClaimResponse();

            res.claimNumber = src.claimNumber;

            if (sr.isSuccess()) {
                res.claimId = sr.getId();
                res.status  = 'Success';

                // Queue a ClaimParticipant for this Claim
                responseIndexToParticipantIndex.put(i, participantsToInsert.size());
                participantsToInsert.add(new ClaimParticipant(
                    ClaimId              = sr.getId(),
                    ParticipantAccountId = src.accountId,
                    Roles                = 'Claimee'
                ));
            } else {
                res.claimId            = null;
                res.claimParticipantId = null;
                List<String> errors    = new List<String>();
                for (Database.Error err : sr.getErrors()) {
                    errors.add(err.getMessage());
                }
                res.status = 'Error creating Claim: ' + String.join(errors, '; ');
            }

            responses.add(res);
        }

        // ── Step 3: Bulk insert ClaimParticipants ────────────────────────────
        if (!participantsToInsert.isEmpty()) {
            Database.SaveResult[] participantSaveResults =
                Database.insert(participantsToInsert, false);

            // Write participant results back to their corresponding response
            for (Integer responseIdx : responseIndexToParticipantIndex.keySet()) {
                Integer participantIdx = responseIndexToParticipantIndex.get(responseIdx);
                Database.SaveResult psr = participantSaveResults[participantIdx];
                ClaimResponse res = responses[responseIdx];

                if (psr.isSuccess()) {
                    res.claimParticipantId = psr.getId();
                } else {
                    List<String> errors = new List<String>();
                    for (Database.Error err : psr.getErrors()) {
                        errors.add(err.getMessage());
                    }
                    // Claim succeeded but participant failed — surface both outcomes
                    res.status = 'Claim created. Error creating ClaimParticipant: '
                                 + String.join(errors, '; ');
                }
            }
        }

        return responses;
    }
}