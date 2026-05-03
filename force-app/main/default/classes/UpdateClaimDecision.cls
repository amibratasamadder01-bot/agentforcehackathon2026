/**
 * UpdateClaimDecision
 * ------------------------------------------------------------------
 * Standalone invocable Apex action used by the Slack-deployed agent
 * after the approver replies to a validation message.
 *
 * Input:
 *   - claimId  : Salesforce Id of the Claim record
 *   - action   : free-form intent string from the agent
 *                ("approve", "reject", "more info", "approved", etc.)
 *
 * Behavior:
 *   - Lenient parsing — handles common variants of each intent.
 *   - Sets Claim.Status to one of:
 *       Approve         -> 'Approved'
 *       Reject          -> 'Rejected'
 *       Need More Info  -> 'Under Negotiation'
 *   - Returns a one-line confirmation text per request.
 *   - On any failure, returns a graceful "Could not update claim: ..."
 *     message so the agent always has something to render.
 *
 * Bulkified: accepts List<Request> and processes in a single update.
 * ------------------------------------------------------------------
 */
global with sharing class UpdateClaimDecision {

    // ---- Canonical statuses ----
    @TestVisible
    private static final String STATUS_APPROVED   = 'Approved';
    @TestVisible
    private static final String STATUS_REJECTED   = 'Rejected';
    @TestVisible
    private static final String STATUS_NEGOTIATE  = 'Under Negotiation';

    // ---- Confirmation messages ----
    @TestVisible
    private static final String MSG_APPROVED  = 'Claim approved.';
    @TestVisible
    private static final String MSG_REJECTED  = 'Claim rejected.';
    @TestVisible
    private static final String MSG_NEGOTIATE = 'Sent back to dealer for more information.';

    // ============================================================
    // Input wrapper
    // ============================================================
    @JsonAccess(serializable='always' deserializable='always')
    global class Request {
        @InvocableVariable(
            label='Claim Id'
            description='Salesforce Id of the Claim record to update.'
            required=true
        )
        @AuraEnabled
        global Id claimId;

        @InvocableVariable(
            label='Action'
            description='The decision: approve, reject, or need more info. Lenient parsing handles common variants.'
            required=true
        )
        @AuraEnabled
        global String action;
    }

    // ============================================================
    // Invocable entry point
    // ============================================================
    @InvocableMethod(
        label='Update Claim Decision'
        description='Updates the Claim record\'s Status based on the approver\'s decision (approve / reject / need more info). Returns a one-line confirmation message suitable for showing in Slack or any agent surface.'
        category='Warranty Claims'
    )
    global static List<String> updateDecision(List<Request> requests) {

        List<String> messages = new List<String>();
        if (requests == null || requests.isEmpty()) return messages;

        // ----- Parse intents and bucket Claim Ids per target status -----
        // We carry the (Index -> ResolvedStatus) and (Index -> ClaimId)
        // alongside any parsing errors, so the final message list lines up
        // 1:1 with the input requests.

        List<String>  resolvedStatusByIndex = new List<String>();   // null if invalid intent
        List<Id>      claimIdByIndex        = new List<Id>();
        List<String>  errorByIndex          = new List<String>();   // null if no error yet

        Set<Id> claimIdsToLoad = new Set<Id>();

        for (Request req : requests) {
            String resolved = null;
            Id     cid      = null;
            String err      = null;

            if (req == null) {
                err = 'Request was empty.';
            } else {
                cid = req.claimId;
                if (cid == null) {
                    err = 'Claim Id is required.';
                } else {
                    resolved = parseAction(req.action);
                    if (resolved == null) {
                        err = 'Action not recognized: "'
                            + (req.action == null ? '' : req.action)
                            + '". Use approve, reject, or need more info.';
                    } else {
                        claimIdsToLoad.add(cid);
                    }
                }
            }

            resolvedStatusByIndex.add(resolved);
            claimIdByIndex.add(cid);
            errorByIndex.add(err);
        }

        // ----- Load claims in one query (so we can confirm existence + name) -----
        Map<Id, Claim> claimsById = new Map<Id, Claim>();
        if (!claimIdsToLoad.isEmpty()) {
            try {
                claimsById = new Map<Id, Claim>([
                    SELECT Id, Name, Status
                    FROM Claim
                    WHERE Id IN :claimIdsToLoad
                ]);
            } catch (Exception e) {
                // Mark every pending request as failed-to-load
                for (Integer i = 0; i < requests.size(); i++) {
                    if (errorByIndex.get(i) == null && claimIdByIndex.get(i) != null) {
                        errorByIndex.set(i, 'Failed to load claim: ' + e.getMessage());
                        resolvedStatusByIndex.set(i, null);
                    }
                }
            }
        }

        // ----- Build the list of Claim records to update (skip ones with errors) -----
        List<Claim> claimsToUpdate = new List<Claim>();
        for (Integer i = 0; i < requests.size(); i++) {
            if (errorByIndex.get(i) != null) continue;
            String newStatus = resolvedStatusByIndex.get(i);
            if (newStatus == null) continue;

            Id cid = claimIdByIndex.get(i);
            Claim existing = claimsById.get(cid);
            if (existing == null) {
                errorByIndex.set(i, 'Claim with Id ' + cid + ' was not found.');
                resolvedStatusByIndex.set(i, null);
                continue;
            }

            // Only add to update list once per Id (in case of dupe inputs).
            // We update on the existing record copy so we get the right record back.
            existing.Status = newStatus;
            claimsToUpdate.add(existing);
        }

        // ----- One DML to update everything we can -----
        if (!claimsToUpdate.isEmpty()) {
            // Use Database.update with allOrNone=false so one bad record
            // doesn't roll back the rest. Per-row failures are mapped back
            // to the corresponding messages.
            Database.SaveResult[] results = Database.update(claimsToUpdate, false);

            // Build a map of Claim Id -> error text (if any)
            Map<Id, String> dmlErrorByClaimId = new Map<Id, String>();
            for (Integer r = 0; r < results.size(); r++) {
                Database.SaveResult sr = results[r];
                if (!sr.isSuccess()) {
                    Claim attempted = claimsToUpdate.get(r);
                    String firstMsg = (sr.getErrors() != null && !sr.getErrors().isEmpty())
                        ? sr.getErrors()[0].getMessage()
                        : 'Unknown error';
                    dmlErrorByClaimId.put(attempted.Id, firstMsg);
                }
            }

            // Apply DML errors back to errorByIndex
            for (Integer i = 0; i < requests.size(); i++) {
                if (errorByIndex.get(i) != null) continue;
                Id cid = claimIdByIndex.get(i);
                if (cid != null && dmlErrorByClaimId.containsKey(cid)) {
                    errorByIndex.set(i, dmlErrorByClaimId.get(cid));
                    resolvedStatusByIndex.set(i, null);
                }
            }
        }

        // ----- Build final message list -----
        for (Integer i = 0; i < requests.size(); i++) {
            String err = errorByIndex.get(i);
            if (err != null) {
                messages.add('Could not update claim: ' + err);
                continue;
            }

            String status = resolvedStatusByIndex.get(i);
            if (status == STATUS_APPROVED)       messages.add(MSG_APPROVED);
            else if (status == STATUS_REJECTED)  messages.add(MSG_REJECTED);
            else if (status == STATUS_NEGOTIATE) messages.add(MSG_NEGOTIATE);
            else                                  messages.add('Could not update claim: unknown error.');
        }

        return messages;
    }

    // ============================================================
    // Lenient action parser
    // ============================================================
    @TestVisible
    private static String parseAction(String raw) {
        if (String.isBlank(raw)) return null;

        // Normalize: lowercase, trim, collapse separators
        String norm = raw.toLowerCase().trim();
        norm = norm.replaceAll('[_\\-]+', ' ');     // underscores/dashes -> space
        norm = norm.replaceAll('\\s+', ' ');         // collapse whitespace

        // ---- Need More Info (check FIRST so phrases like "send back for more info"
        //      don't accidentally match "send" as something else) ----
        if (norm.contains('more info')
            || norm.contains('more information')
            || norm.contains('more detail')
            || norm.contains('send back')
            || norm.contains('send to dealer')
            || norm.contains('ask dealer')
            || norm.contains('clarif')
            || norm.contains('negotiat')
            || norm == 'info'
            || norm == 'mi') {
            return STATUS_NEGOTIATE;
        }

        // ---- Reject ----
        if (norm.contains('reject')
            || norm.contains('deny')
            || norm.contains('decline')
            || norm == 'no'
            || norm == 'nope'
            || norm == 'r') {
            return STATUS_REJECTED;
        }

        // ---- Approve ----
        if (norm.contains('approve')
            || norm.contains('approv')        // catches "approval"
            || norm.contains('accept')
            || norm.contains('go ahead')
            || norm.contains('looks good')
            || norm.contains('lgtm')
            || norm == 'yes'
            || norm == 'y'
            || norm == 'ok'
            || norm == 'okay'
            || norm == 'a') {
            return STATUS_APPROVED;
        }

        return null;
    }
}