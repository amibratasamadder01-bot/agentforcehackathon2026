/**
 * ClaimItemCreator
 *
 * Input  : List<ClaimItemRequest>  → each request carries List<ClaimItemInput>
 * Output : List<ClaimItemResponse> → each response carries List<ClaimItemResult>
 * ─────────────────────────────────────────────────────────────────────────────
 */
public class ClaimItemCreator {

    // ─── Individual Claim Item Input ──────────────────────────────────────────

    public class ClaimItemInput {

        @InvocableVariable(label='Claim Item Name'
            description='Short, specific name derived from claim reason (e.g. Engine, Transmission)'
            required=true)
        public String claimItemName;

        @InvocableVariable(label='Claim Description'
            description='Summary of the claim reason for this item'
            required=true)
        public String claimDescription;

        @InvocableVariable(label='Vehicle Record Id'
            description='Salesforce Record Id of the Vehicle (not the VIN)'
            required=true)
        public String vehicleId;

        @InvocableVariable(label='Asset Id'
            description='Salesforce Record Id of the Asset associated with the claim item'
            required=true)
        public String assetId;

        @InvocableVariable(label='Claim Record Id'
            description='Salesforce Record Id of the parent Claim record'
            required=true)
        public String claimId;
        
        @InvocableVariable(label = 'Testing done')
        public string testingDone;
    }

    // ─── Individual Claim Item Result ─────────────────────────────────────────

    public class ClaimItemResult {

        @InvocableVariable(label='Claim Item Name'
            description='Name of the created Claim Item')
        public String claimItemName;

        @InvocableVariable(label='Claim Description'
            description='Description of the created Claim Item')
        public String claimDescription;

        @InvocableVariable(label='Claim Item Record Id'
            description='Salesforce Record Id of the newly created Claim Item')
        public String claimItemId;

        @InvocableVariable(label='Status'
            description='Success or Error message for this item')
        public String status;
    }

    // ─── Outer Request Wrapper (holds the list of items for one invocation) ───

    public class ClaimItemRequest {

        @InvocableVariable(label='Claim Items'
            description='List of all Claim Item inputs to be created in a single call'
            required=true)
        public List<ClaimItemInput> claimItems;
    }

    // ─── Outer Response Wrapper (holds the list of results for one invocation) ─

    public class ClaimItemResponse {

        @InvocableVariable(label='Claim Items Created'
            description='List of all Claim Item results returned from a single call')
        public List<ClaimItemResult> claimItemsCreated;
    }

    // ─── Invocable Method ─────────────────────────────────────────────────────

    @InvocableMethod(
        label='Create Claim Items'
        description='Creates one or more Claim Item records linked to a Claim, Vehicle, and Asset. Accepts and returns a list of records as a single unit.'
    )
    public static List<ClaimItemResponse> createClaimItems(List<ClaimItemRequest> requests) {

        List<ClaimItemResponse> responses = new List<ClaimItemResponse>();

        if (requests == null || requests.isEmpty()) {
            return responses;
        }

        // Process each request (typically one per Flow interview)
        for (ClaimItemRequest request : requests) {

            ClaimItemResponse response = new ClaimItemResponse();
            response.claimItemsCreated = new List<ClaimItemResult>();

            if (request.claimItems == null || request.claimItems.isEmpty()) {
                responses.add(response);
                continue;
            }

            // Build sObject list for bulk DML
            List<ClaimItem> toInsert = new List<ClaimItem>();
            for (ClaimItemInput item : request.claimItems) {
                toInsert.add(new ClaimItem(
                    Name        = item.claimItemName,
                    Description = item.claimDescription,
                    VehicleId   = item.vehicleId,
                    AssetId     = item.assetId,
                    ClaimId     = item.claimId,
                    testing_done__c = item.testingDone
                ));
            }

            // Bulk insert — partial success so one bad record won't fail the rest
            Database.SaveResult[] saveResults = Database.insert(toInsert, false);

            // Map each SaveResult back to a ClaimItemResult
            for (Integer i = 0; i < saveResults.size(); i++) {
                Database.SaveResult sr  = saveResults[i];
                ClaimItemInput      src = request.claimItems[i];
                ClaimItemResult     res = new ClaimItemResult();

                res.claimItemName    = src.claimItemName;
                res.claimDescription = src.claimDescription;

                if (sr.isSuccess()) {
                    res.claimItemId = sr.getId();
                    res.status      = 'Success';
                } else {
                    res.claimItemId = null;
                    List<String> errors = new List<String>();
                    for (Database.Error err : sr.getErrors()) {
                        errors.add(err.getMessage());
                    }
                    res.status = 'Error: ' + String.join(errors, '; ');
                }

                response.claimItemsCreated.add(res);
            }

            responses.add(response);
        }

        return responses;
    }
}