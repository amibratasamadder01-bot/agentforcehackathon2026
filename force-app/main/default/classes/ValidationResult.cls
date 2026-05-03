/**
 * ValidationResult
 * ------------------------------------------------------------------
 * Top-level data structure referenced by the Custom Lightning Type
 * "Claim Validation Result". The LWC reads its fields via @api value.
 *
 * IMPORTANT: This class does NOT use @InvocableVariable on its fields.
 * The wrapper class ValidationOutput exposes the entire ValidationResult
 * as a single @InvocableVariable, which is the pattern required for
 * the CLT picker to appear in the Output Rendering dropdown.
 * ------------------------------------------------------------------
 */
@JsonAccess(serializable='always' deserializable='always')
global class ValidationResult {

    @AuraEnabled
    global Id claimId;

    @AuraEnabled
    global String summary;

    @AuraEnabled
    global Boolean hasIssues;

    @AuraEnabled
    global List<String> coverageIssueMessages;

    @AuraEnabled
    global List<String> amountIssueMessages;

    global ValidationResult() {
        this.coverageIssueMessages = new List<String>();
        this.amountIssueMessages   = new List<String>();
        this.hasIssues             = false;
    }
}