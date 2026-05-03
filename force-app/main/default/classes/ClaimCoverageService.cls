/**
 * @description Invocable service class to create ClaimCoverage and
 *              ClaimCoveragePaymentDetail records from a Flow.
 *
 *  Flow:
 *  1. Query ClaimParticipant WHERE ClaimId IN inputClaimIds
 *     Build map: ClaimId → ClaimParticipant.Id
 *  2. Query ProductFaultCode WHERE Name IN faultCodeNames
 *     Build map: FaultCode.Name → FaultCode.Id
 *  3. Insert ClaimCoverage per item in inputWrappers
 *     Fields : ClaimId, ClaimItemId, AssetWarrantyId,
 *              ClaimParticipantId (ClaimParticipant.Id resolved above),
 *              FaultCodeId (resolved from name via map), Status (defaulted to "Open")
 *  4. For every successfully created ClaimCoverage insert one
 *     ClaimCoveragePaymentDetail:
 *     Fields : ClaimCoverageId, ChargeType ("Labor"), ClaimedAmount,
 *              Status ("Open"), ChargeTypeCodeId (FaultCodeId),
 *              Name (<coverageName> + " - Labor")
 *  5. Return one InvocableResponse that contains:
 *       - List<ClaimCoverageResult>   coverageResults
 *       - List<PaymentDetailResult>   paymentDetailResults
 */
public without sharing class ClaimCoverageService {

    // =========================================================
    // CONSTANTS
    // =========================================================

    private static final String STATUS_OPEN  = 'Open';
    private static final String CHARGE_LABOR = 'Labor';
    private static final String LABOR_SUFFIX = ' - Labor';

    // =========================================================
    // INPUT WRAPPER
    // =========================================================

    public class ClaimCoverageInputWrapper {

        @InvocableVariable(label='Claim Id' required=true)
        public String claimId;

        @InvocableVariable(label='Claim Item Id' required=true)
        public String claimItemId;

        @InvocableVariable(label='Asset Warranty Id')
        public String assetWarrantyId;

        @InvocableVariable(label='Fault Code Name')  // e.g. "PFC-0001"
        public String faultCodeId;                   // field name kept for Flow compatibility

        @InvocableVariable(label='Name' required=true)
        public String name;

        @InvocableVariable(label='Claim Amount')
        public Decimal claimAmount;
    }

    // =========================================================
    // INVOCABLE REQUEST  (holds the full input list)
    // =========================================================

    public class InvocableRequest {

        @InvocableVariable(label='Claim Coverage Input List' required=true)
        public List<ClaimCoverageInputWrapper> inputWrappers;
    }

    // =========================================================
    // RESULT WRAPPERS
    // =========================================================

    public class ClaimCoverageResult {

        @InvocableVariable(label='Is Success')
        public Boolean isSuccess;

        @InvocableVariable(label='Claim Coverage Id')
        public String claimCoverageId;

        @InvocableVariable(label='Claim Id')
        public String claimId;

        @InvocableVariable(label='Claim Item Id')
        public String claimItemId;

        @InvocableVariable(label='Name')
        public String name;

        @InvocableVariable(label='Error Message')
        public String errorMessage;
    }

    public class PaymentDetailResult {

        @InvocableVariable(label='Is Success')
        public Boolean isSuccess;

        @InvocableVariable(label='Payment Detail Id')
        public String paymentDetailId;

        @InvocableVariable(label='Claim Coverage Id')
        public String claimCoverageId;

        @InvocableVariable(label='Claim Item Id')
        public String claimItemId;

        @InvocableVariable(label='Name')
        public String name;

        @InvocableVariable(label='Error Message')
        public String errorMessage;
    }

    // =========================================================
    // INVOCABLE RESPONSE  (holds both result lists)
    // =========================================================

    public class InvocableResponse {

        @InvocableVariable(label='Claim Coverage Results')
        public List<ClaimCoverageResult> coverageResults;

        @InvocableVariable(label='Payment Detail Results')
        public List<PaymentDetailResult> paymentDetailResults;

        public InvocableResponse() {
            this.coverageResults      = new List<ClaimCoverageResult>();
            this.paymentDetailResults = new List<PaymentDetailResult>();
        }
    }

    // =========================================================
    // INVOCABLE METHOD
    // =========================================================

    @InvocableMethod(
        label='Create Claim Coverage with Payment Detail'
        description='Bulk-inserts ClaimCoverage and ClaimCoveragePaymentDetail records. Pass the full list in a single action call.'
        category='Claims'
    )
    public static List<InvocableResponse> createClaimCoveragesWithPaymentDetails(
        List<InvocableRequest> requests
    ) {
        List<InvocableResponse> responses = new List<InvocableResponse>();

        if (requests == null || requests.isEmpty()) {
            return responses;
        }

        for (InvocableRequest request : requests) {
            responses.add(processRequest(request));
        }

        return responses;
    }

    // =========================================================
    // PRIVATE HELPER
    // =========================================================

    private static InvocableResponse processRequest(InvocableRequest request) {

        InvocableResponse response = new InvocableResponse();

        List<ClaimCoverageInputWrapper> inputWrappers = request.inputWrappers;

        if (inputWrappers == null || inputWrappers.isEmpty()) {
            return response;
        }

        // ── STEP 1 : Resolve ClaimParticipant.Id by ClaimId ──────────────────
        //  Single SOQL — map ClaimId → ClaimParticipant.Id

        Set<String> claimIds = new Set<String>();
        for (ClaimCoverageInputWrapper w : inputWrappers) {
            if (String.isNotBlank(w.claimId)) {
                claimIds.add(w.claimId);
            }
        }

        Map<String, String> claimIdToParticipantId = new Map<String, String>();
        if (!claimIds.isEmpty()) {
            for (ClaimParticipant cp : [
                SELECT Id, ClaimId
                FROM   ClaimParticipant
                WHERE  ClaimId IN :claimIds
            ]) {
                claimIdToParticipantId.put(cp.ClaimId, cp.Id);
            }
        }

        // ── STEP 2 : Resolve ProductFaultCode.Id by Name ─────────────────────
        //  Single SOQL — map FaultCode.Name (e.g. "PFC-0001") → FaultCode.Id

        Set<String> faultCodeNames = new Set<String>();
        for (ClaimCoverageInputWrapper w : inputWrappers) {
            if (String.isNotBlank(w.faultCodeId)) {  // contains the Name at this point
                faultCodeNames.add(w.faultCodeId);
            }
        }

        Map<String, String> faultCodeNameToId = new Map<String, String>();
        if (!faultCodeNames.isEmpty()) {
            for (ProductFaultCode pfc : [
                SELECT Id, Name
                FROM   ProductFaultCode
                WHERE  Name IN :faultCodeNames
            ]) {
                faultCodeNameToId.put(pfc.Name, pfc.Id);
            }
        }

        // ── STEP 3 : Build ClaimCoverage sObjects ────────────────────────────

        List<ClaimCoverage>       coveragesToInsert = new List<ClaimCoverage>();
        List<ClaimCoverageResult> coverageResults   = new List<ClaimCoverageResult>();
        List<Integer>             resultIndexMap    = new List<Integer>();

        for (ClaimCoverageInputWrapper wrapper : inputWrappers) {

            ClaimCoverageResult res = new ClaimCoverageResult();
            res.claimId     = wrapper.claimId;
            res.claimItemId = wrapper.claimItemId;
            res.name        = wrapper.name;
            res.isSuccess   = false;

            if (String.isBlank(wrapper.claimId)) {
                res.errorMessage = 'ClaimId is required.';
                coverageResults.add(res);
                continue;
            }

            // Resolve the FaultCode name → Salesforce record Id
            String resolvedFaultCodeId = String.isNotBlank(wrapper.faultCodeId)
                ? faultCodeNameToId.get(wrapper.faultCodeId)
                : null;

            ClaimCoverage cov      = new ClaimCoverage();
            cov.ClaimId            = wrapper.claimId;
            cov.ClaimItemId        = wrapper.claimItemId;
            cov.AssetWarrantyId    = wrapper.assetWarrantyId;
            cov.ClaimParticipantId = claimIdToParticipantId.get(wrapper.claimId);
            cov.FaultCodeId        = resolvedFaultCodeId;   // ← resolved Id
            cov.Name               = wrapper.name;
            cov.InternalReserveMode = 'CoverageReserve';
            cov.Status             = STATUS_OPEN;

            coveragesToInsert.add(cov);
            resultIndexMap.add(coverageResults.size());
            coverageResults.add(res);
        }

        response.coverageResults = coverageResults;

        if (coveragesToInsert.isEmpty()) {
            return response;
        }

        // ── STEP 4 : Insert ClaimCoverage (partial success) ──────────────────

        Database.SaveResult[] coverageSaveResults =
            Database.insert(coveragesToInsert, false);

        List<ClaimCoveragePaymentDetail> detailsToInsert   = new List<ClaimCoveragePaymentDetail>();
        List<ClaimCoverageInputWrapper>  detailWrapperMap  = new List<ClaimCoverageInputWrapper>();
        List<String>                     detailCoverageIds = new List<String>();

        for (Integer i = 0; i < coverageSaveResults.size(); i++) {
            Database.SaveResult       sr     = coverageSaveResults[i];
            Integer                   resIdx = resultIndexMap[i];
            ClaimCoverageResult       res    = coverageResults[resIdx];
            ClaimCoverageInputWrapper wrp    = inputWrappers[i];

            if (sr.isSuccess()) {
                res.isSuccess       = true;
                res.claimCoverageId = sr.getId();

                // Resolve FaultCode name → Id again for PaymentDetail
                String resolvedFaultCodeId = String.isNotBlank(wrp.faultCodeId)
                    ? faultCodeNameToId.get(wrp.faultCodeId)
                    : null;

                ClaimCoveragePaymentDetail detail = new ClaimCoveragePaymentDetail();
                detail.ClaimCoverageId  = sr.getId();
                detail.ChargeType       = CHARGE_LABOR;
                detail.ClaimedAmount    = wrp.claimAmount;
                detail.Status           = STATUS_OPEN;
                detail.ChargeTypeCodeId = resolvedFaultCodeId;  // ← resolved Id
                detail.Name             = wrp.name + LABOR_SUFFIX;

                detailsToInsert.add(detail);
                detailWrapperMap.add(wrp);
                detailCoverageIds.add(sr.getId());

            } else {
                List<String> errors = new List<String>();
                for (Database.Error err : sr.getErrors()) {
                    errors.add(err.getMessage());
                }
                res.errorMessage = String.join(errors, '; ');
            }
        }

        // ── STEP 5 : Insert ClaimCoveragePaymentDetail (partial success) ─────

        if (detailsToInsert.isEmpty()) {
            return response;
        }

        Database.SaveResult[] detailSaveResults =
            Database.insert(detailsToInsert, false);

        for (Integer j = 0; j < detailSaveResults.size(); j++) {
            Database.SaveResult       sr    = detailSaveResults[j];
            ClaimCoverageInputWrapper wrp   = detailWrapperMap[j];
            String                    covId = detailCoverageIds[j];

            PaymentDetailResult detailRes = new PaymentDetailResult();
            detailRes.claimCoverageId = covId;
            detailRes.claimItemId     = wrp.claimItemId;
            detailRes.name            = wrp.name + LABOR_SUFFIX;
            detailRes.isSuccess       = false;

            if (sr.isSuccess()) {
                detailRes.isSuccess       = true;
                detailRes.paymentDetailId = sr.getId();
            } else {
                List<String> errors = new List<String>();
                for (Database.Error err : sr.getErrors()) {
                    errors.add(err.getMessage());
                }
                detailRes.errorMessage = String.join(errors, '; ');
            }

            response.paymentDetailResults.add(detailRes);
        }

        return response;
    }
}