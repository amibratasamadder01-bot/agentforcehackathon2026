/**
 * ValidateClaimFaultCodesForSlack
 * ------------------------------------------------------------------
 * Standalone invocable Apex action for an agent deployed in Slack.
 *
 * Functionally identical to ValidateClaimFaultCodes — runs the same
 * two-stage validation and writes the same DB updates — but returns
 * a SINGLE Slack-mrkdwn-formatted String per claim instead of a
 * structured ValidationResult. This avoids the LWC-rendering pipeline
 * entirely so the agent works cleanly inside Slack.
 *
 * STAGE 1 — Fault code coverage validation
 *   For each ClaimCoverage on the Claim, verifies that the fault code
 *   (ClaimCoverage.FaultCodeId) is listed as a covered code under the
 *   warranty terms associated with the Claim's Product:
 *      Claim.Product
 *        -> ProductWarrantyTerm.CoveredProductId
 *        -> WarrantyTerm
 *        -> WarrantyTermCoverage.CoveredCodeId
 *   Coverages that fail are stamped with Approvers_Comment__c.
 *
 * STAGE 2 — Labor cost validation (only on coverages that PASSED Stage 1)
 *   For each ClaimCoveragePaymentDetail (CCPD) where ChargeType = 'Labor':
 *     1. CCPD.ChargeTypeCodeId points directly to a labor CodeSet
 *     2. ProductLaborCode.LaborCodeId = laborCodeSetId  -> EstimatedEffort
 *     3. expectedAmount = EstimatedEffort * LABOR_RATE_PER_HOUR
 *     4. If ClaimedAmount > expectedAmount:
 *          - Comment = dynamic message
 *          - Status  = 'Stopped'
 *
 * Returns List<String> — one Slack-mrkdwn string per Claim Id.
 * ------------------------------------------------------------------
 */
global with sharing class ValidateClaimFaultCodesForSlack {

    // ---- Constants ----
    @TestVisible
    private static final String UNCOVERED_FAULT_MESSAGE =
        'This fault code is not covered. Currently, delete this and resubmit the claim.';

    @TestVisible
    private static final Decimal LABOR_RATE_PER_HOUR = 70;

    @TestVisible
    private static final String CHARGE_TYPE_LABOR = 'Labor';

    @TestVisible
    private static final String CCPD_STATUS_STOPPED = 'Stopped';

    // ============================================================
    // Input wrapper
    // ============================================================
    @JsonAccess(serializable='always' deserializable='always')
    global class Request {
        @InvocableVariable(
            label='Claim Id'
            description='Salesforce Id of the Claim record to validate.'
            required=true
        )
        @AuraEnabled
        global Id claimId;
    }

    // ============================================================
    // Invocable entry point — returns List<String>
    // ============================================================
    @InvocableMethod(
        label='Validate Claim Fault Codes Rich Text'
        description='Validates fault codes (Stage 1) and labor amounts (Stage 2) for the given Claim. Stamps comments on failed records and returns a Slack-mrkdwn-formatted summary string suitable for direct rendering in Slack.'
        category='Warranty Claims'
    )
    global static List<String> validate(List<Request> requests) {

        List<String> messages = new List<String>();
        if (requests == null || requests.isEmpty()) return messages;

        Set<Id> claimIds = new Set<Id>();
        for (Request req : requests) {
            if (req != null && req.claimId != null) claimIds.add(req.claimId);
        }

        if (claimIds.isEmpty()) {
            for (Integer i = 0; i < requests.size(); i++) {
                messages.add(buildSlackMessageForError('No Claim Id provided.'));
            }
            return messages;
        }

        // ============================================================
        // STAGE 1 — Load Claims, Coverages, build allowed fault-code sets
        // ============================================================
        Map<Id, Claim> claimsById = new Map<Id, Claim>([
            SELECT Id, Name, ProductId
            FROM Claim
            WHERE Id IN :claimIds
        ]);

        List<ClaimCoverage> allCoverages = [
            SELECT Id, Name, ClaimId, FaultCodeId, FaultCode.Name,
                   Approvers_Comment__c
            FROM ClaimCoverage
            WHERE ClaimId IN :claimIds
        ];

        Map<Id, List<ClaimCoverage>> coveragesByClaim = new Map<Id, List<ClaimCoverage>>();
        for (Id cId : claimIds) coveragesByClaim.put(cId, new List<ClaimCoverage>());
        for (ClaimCoverage cc : allCoverages) {
            if (coveragesByClaim.containsKey(cc.ClaimId)) {
                coveragesByClaim.get(cc.ClaimId).add(cc);
            }
        }

        Set<Id> productIds = new Set<Id>();
        for (Claim c : claimsById.values()) {
            if (c.ProductId != null) productIds.add(c.ProductId);
        }
        Map<Id, Set<Id>> allowedFaultCodesByProduct = buildAllowedFaultCodesByProduct(productIds);

        // ----- Run Stage 1, track passed/failed -----
        Map<Id, List<ClaimCoverage>> passedCoveragesByClaim = new Map<Id, List<ClaimCoverage>>();
        Map<Id, List<String>>        coverageMsgsByClaim    = new Map<Id, List<String>>();
        List<ClaimCoverage>          coveragesToUpdate      = new List<ClaimCoverage>();

        for (Id cId : claimIds) {
            passedCoveragesByClaim.put(cId, new List<ClaimCoverage>());
            coverageMsgsByClaim.put(cId, new List<String>());
        }

        for (Id cId : claimIds) {
            Claim claim = claimsById.get(cId);
            if (claim == null) continue;

            List<ClaimCoverage> claimCoverages = coveragesByClaim.get(cId);
            if (claimCoverages == null || claimCoverages.isEmpty()) continue;

            // No product -> all coverages fail Stage 1
            if (claim.ProductId == null) {
                for (ClaimCoverage cc : claimCoverages) {
                    cc.Approvers_Comment__c = UNCOVERED_FAULT_MESSAGE;
                    coveragesToUpdate.add(cc);
                    coverageMsgsByClaim.get(cId).add(buildCoverageDisplayMessage(cc));
                }
                continue;
            }

            Set<Id> allowedCodes = allowedFaultCodesByProduct.get(claim.ProductId);
            if (allowedCodes == null) allowedCodes = new Set<Id>();

            for (ClaimCoverage cc : claimCoverages) {
                Boolean isMissing   = (cc.FaultCodeId == null);
                Boolean isUncovered = (!isMissing && !allowedCodes.contains(cc.FaultCodeId));

                if (isMissing || isUncovered) {
                    cc.Approvers_Comment__c = UNCOVERED_FAULT_MESSAGE;
                    coveragesToUpdate.add(cc);
                    coverageMsgsByClaim.get(cId).add(buildCoverageDisplayMessage(cc));
                } else {
                    passedCoveragesByClaim.get(cId).add(cc);
                }
            }
        }

        // ============================================================
        // STAGE 2 — Validate labor amounts on passed coverages only
        // ============================================================
        Set<Id> passedCoverageIds = new Set<Id>();
        for (List<ClaimCoverage> passList : passedCoveragesByClaim.values()) {
            for (ClaimCoverage cc : passList) passedCoverageIds.add(cc.Id);
        }

        Map<Id, List<String>> amountMsgsByClaim = new Map<Id, List<String>>();
        for (Id cId : claimIds) amountMsgsByClaim.put(cId, new List<String>());

        List<ClaimCoveragePaymentDetail> ccpdsToUpdate = new List<ClaimCoveragePaymentDetail>();

        if (!passedCoverageIds.isEmpty()) {
            List<ClaimCoveragePaymentDetail> laborCcpds = [
                SELECT Id, Name, ClaimCoverageId, ClaimCoverage.ClaimId,
                       ClaimedAmount, ChargeType, ChargeTypeCodeId,
                       Status, Comment
                FROM ClaimCoveragePaymentDetail
                WHERE ClaimCoverageId IN :passedCoverageIds
                  AND ChargeType = :CHARGE_TYPE_LABOR
            ];

            if (!laborCcpds.isEmpty()) {

                Set<Id> laborCodeSetIds = new Set<Id>();
                for (ClaimCoveragePaymentDetail ccpd : laborCcpds) {
                    if (ccpd.ChargeTypeCodeId != null) {
                        laborCodeSetIds.add(ccpd.ChargeTypeCodeId);
                    }
                }

                Map<Id, Decimal> effortByLaborCodeSet = new Map<Id, Decimal>();
                if (!laborCodeSetIds.isEmpty()) {
                    for (ProductLaborCode plc : [
                        SELECT Id, LaborCodeId, EstimatedEffort
                        FROM ProductLaborCode
                        WHERE LaborCodeId IN :laborCodeSetIds
                    ]) {
                        if (plc.LaborCodeId != null && plc.EstimatedEffort != null) {
                            effortByLaborCodeSet.put(plc.LaborCodeId, plc.EstimatedEffort);
                        }
                    }
                }

                for (ClaimCoveragePaymentDetail ccpd : laborCcpds) {
                    if (ccpd.ChargeTypeCodeId == null) continue;
                    Decimal estimatedEffort = effortByLaborCodeSet.get(ccpd.ChargeTypeCodeId);
                    if (estimatedEffort == null) continue;
                    if (ccpd.ClaimedAmount == null) continue;

                    Decimal expected = estimatedEffort * LABOR_RATE_PER_HOUR;

                    if (ccpd.ClaimedAmount > expected) {
                        String dbMsg = buildLaborErrorMessage(
                            ccpd.ClaimedAmount, expected, estimatedEffort, LABOR_RATE_PER_HOUR
                        );
                        ccpd.Comment = dbMsg;
                        ccpd.Status  = CCPD_STATUS_STOPPED;
                        ccpdsToUpdate.add(ccpd);

                        Id parentClaimId = (ccpd.ClaimCoverage != null)
                            ? ccpd.ClaimCoverage.ClaimId : null;
                        if (parentClaimId != null && amountMsgsByClaim.containsKey(parentClaimId)) {
                            amountMsgsByClaim.get(parentClaimId).add(
                                buildAmountDisplayMessage(ccpd, expected, estimatedEffort)
                            );
                        }
                    }
                }
            }
        }

        // ============================================================
        // BUILD a Slack-mrkdwn message per request
        // ============================================================
        for (Request req : requests) {
            Id claimId = (req == null) ? null : req.claimId;

            if (claimId == null) {
                messages.add(buildSlackMessageForError('No Claim Id provided.'));
                continue;
            }

            Claim claim = claimsById.get(claimId);
            if (claim == null) {
                messages.add(buildSlackMessageForError('Claim with Id ' + claimId + ' was not found.'));
                continue;
            }

            String claimName = claim.Name;
            List<ClaimCoverage> allCovs = coveragesByClaim.get(claimId);

            if (allCovs == null || allCovs.isEmpty()) {
                messages.add(buildSlackMessageForInfo(
                    claimName,
                    'Claim ' + claimName + ' has no claim coverages to validate.'
                ));
                continue;
            }

            List<String> covMsgs = coverageMsgsByClaim.get(claimId);
            List<String> amtMsgs = amountMsgsByClaim.get(claimId);

            Integer failCovCount  = covMsgs.size();
            Integer failCcpdCount = amtMsgs.size();
            Boolean hasIssues     = (failCovCount > 0 || failCcpdCount > 0);

            String summary = buildSummary(
                claimName, allCovs.size(), failCovCount, failCcpdCount,
                claim.ProductId == null
            );

            messages.add(buildSlackMessage(
                claimName, summary, hasIssues, covMsgs, amtMsgs
            ));
        }

        // ============================================================
        // PERSIST
        // ============================================================
        if (!coveragesToUpdate.isEmpty()) update coveragesToUpdate;
        if (!ccpdsToUpdate.isEmpty())     update ccpdsToUpdate;

        return messages;
    }

    // ============================================================
    // Helpers (duplicated from ValidateClaimFaultCodes by design —
    // this class is intentionally standalone so the Slack agent
    // is decoupled from the LWC pipeline).
    // ============================================================

    private static Map<Id, Set<Id>> buildAllowedFaultCodesByProduct(Set<Id> productIds) {
        Map<Id, Set<Id>> allowedByProduct = new Map<Id, Set<Id>>();
        for (Id pId : productIds) allowedByProduct.put(pId, new Set<Id>());
        if (productIds.isEmpty()) return allowedByProduct;

        Map<Id, Set<Id>> warrantyTermsByProduct = new Map<Id, Set<Id>>();
        for (Id pId : productIds) warrantyTermsByProduct.put(pId, new Set<Id>());

        for (ProductWarrantyTerm pwt : [
            SELECT Id, CoveredProductId, WarrantyTermId
            FROM ProductWarrantyTerm
            WHERE CoveredProductId IN :productIds
              AND WarrantyTermId != null
        ]) {
            warrantyTermsByProduct.get(pwt.CoveredProductId).add(pwt.WarrantyTermId);
        }

        Set<Id> allWarrantyTermIds = new Set<Id>();
        for (Set<Id> ids : warrantyTermsByProduct.values()) allWarrantyTermIds.addAll(ids);

        Map<Id, Set<Id>> codesByWarrantyTerm = new Map<Id, Set<Id>>();
        if (!allWarrantyTermIds.isEmpty()) {
            for (WarrantyTermCoverage wtc : [
                SELECT Id, WarrantyTermId, CoveredCodeId
                FROM WarrantyTermCoverage
                WHERE WarrantyTermId IN :allWarrantyTermIds
                  AND CoveredCodeId != null
            ]) {
                if (!codesByWarrantyTerm.containsKey(wtc.WarrantyTermId)) {
                    codesByWarrantyTerm.put(wtc.WarrantyTermId, new Set<Id>());
                }
                codesByWarrantyTerm.get(wtc.WarrantyTermId).add(wtc.CoveredCodeId);
            }
        }

        for (Id pId : productIds) {
            Set<Id> bag = allowedByProduct.get(pId);
            for (Id wtId : warrantyTermsByProduct.get(pId)) {
                Set<Id> wtCodes = codesByWarrantyTerm.get(wtId);
                if (wtCodes != null) bag.addAll(wtCodes);
            }
        }
        return allowedByProduct;
    }

    private static String buildLaborErrorMessage(Decimal claimed, Decimal expected,
                                                  Decimal hours, Decimal rate) {
        return 'The claimed amount of ' + formatAmount(claimed)
             + ' exceeds the expected amount of ' + formatAmount(expected)
             + ' (' + hours.stripTrailingZeros().toPlainString() + ' hours x '
             + formatAmount(rate) + '/hour agreed rate). '
             + 'The amount of money you have claimed for this labor cost is not '
             + 'matching our estimated hours and agreed-upon service expenses. '
             + 'Please correct and resubmit.';
    }

    private static String buildCoverageDisplayMessage(ClaimCoverage cc) {
        String coverageLabel = String.isBlank(cc.Name) ? 'Unnamed coverage' : cc.Name;
        String faultLabel = (cc.FaultCode != null && String.isNotBlank(cc.FaultCode.Name))
            ? cc.FaultCode.Name : '[no fault code set]';
        return 'Coverage ' + coverageLabel
             + ': fault code \'' + faultLabel
             + '\' is not listed in the warranty term coverage for this product. '
             + 'This claim line cannot be approved under warranty.';
    }

    private static String buildAmountDisplayMessage(ClaimCoveragePaymentDetail ccpd,
                                                     Decimal expected, Decimal hours) {
        String ccpdLabel = String.isBlank(ccpd.Name) ? 'Unnamed payment detail' : ccpd.Name;
        Decimal excess   = ccpd.ClaimedAmount - expected;
        String hoursStr  = hours.stripTrailingZeros().toPlainString();

        return 'Payment detail ' + ccpdLabel
             + ': claimed amount ' + formatAmount(ccpd.ClaimedAmount)
             + ' exceeds the agreed reimbursement of ' + formatAmount(expected)
             + ' (estimated effort ' + hoursStr + ' hrs x '
             + formatAmount(LABOR_RATE_PER_HOUR) + '/hour). '
             + 'Excess of ' + formatAmount(excess)
             + ' flagged. Status set to Stopped pending dealer revision.';
    }

    private static String formatAmount(Decimal d) {
        if (d == null) return '0.00';
        return d.setScale(2).toPlainString();
    }

    private static String buildSummary(String claimName, Integer totalCovs,
                                        Integer failCovs, Integer failCcpds,
                                        Boolean noProduct) {
        if (noProduct) {
            return 'Claim ' + claimName + ' has no associated Product, so warranty coverage '
                 + 'cannot be validated. ' + failCovs + ' coverage(s) flagged.';
        }
        if (failCovs == 0 && failCcpds == 0) {
            return 'Claim ' + claimName + ' passed validation. All ' + totalCovs
                 + ' coverage(s) reference covered fault codes and all labor amounts are within agreed limits.';
        }
        List<String> parts = new List<String>();
        if (failCovs  > 0) parts.add(failCovs  + ' coverage(s) with uncovered fault codes');
        if (failCcpds > 0) parts.add(failCcpds + ' labor payment detail(s) with over-claimed amounts (status set to Stopped)');
        return 'Claim ' + claimName + ' has issues: ' + String.join(parts, '; ') + '.';
    }

    /* ============================================================
     * Plain text formatters — no emoji, no markdown, no asterisks.
     * Just clean text that renders cleanly in any surface.
     * ============================================================ */

    private static String buildSlackMessage(String claimName, String summary,
                                             Boolean hasIssues,
                                             List<String> covMsgs,
                                             List<String> amtMsgs) {
        String status = hasIssues ? 'Action Required' : 'Approved';
        String label  = String.isNotBlank(claimName) ? ('Claim ' + claimName) : 'Claim Validation';

        List<String> lines = new List<String>();
        lines.add('Warranty Claim Validation — ' + label);
        lines.add('');
        lines.add('Status: ' + status);

        if (String.isNotBlank(summary)) {
            lines.add('Summary: ' + summary);
        }

        Boolean hasCov = (covMsgs != null && !covMsgs.isEmpty());
        Boolean hasAmt = (amtMsgs != null && !amtMsgs.isEmpty());

        if (hasCov) {
            lines.add('');
            lines.add('Coverage Issues (' + covMsgs.size() + ')');
            for (String m : covMsgs) {
                lines.add('- ' + m);
            }
        }

        if (hasAmt) {
            lines.add('');
            lines.add('Amount Issues (' + amtMsgs.size() + ')');
            for (String m : amtMsgs) {
                lines.add('- ' + m);
            }
        }

        return String.join(lines, '\n');
    }

    private static String buildSlackMessageForError(String text) {
        return 'Warranty Claim Validation\n\n' + text;
    }

    private static String buildSlackMessageForInfo(String claimName, String text) {
        String label = String.isNotBlank(claimName) ? ('Claim ' + claimName) : 'Claim Validation';
        return 'Warranty Claim Validation — ' + label + '\n\n' + text;
    }
}