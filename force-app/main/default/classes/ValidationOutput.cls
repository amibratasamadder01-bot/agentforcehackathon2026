/**
 * ValidationOutput
 * ------------------------------------------------------------------
 * Wrapper class returned by ValidateClaimFaultCodes.validate().
 *
 * Holds a SINGLE @InvocableVariable field of type ValidationResult.
 * This is the pattern that makes the agent action's Output panel show
 * exactly ONE output ("validationResult") with Data Type
 * @apexClassType/c__ValidationResult — and the Output Rendering
 * dropdown will then offer the "Claim Validation Result" CLT.
 *
 * Mirrors the FlightResponse / AvailableFlight pattern from the
 * official Salesforce CLT documentation.
 * ------------------------------------------------------------------
 */
@JsonAccess(serializable='always' deserializable='always')
global class ValidationOutput {

    @InvocableVariable(
        label='Validation Result'
        description='Wraps the ValidationResult so the CLT can render it as one output.'
    )
    @AuraEnabled
    global ValidationResult validationResult;

    global ValidationOutput() {}

    global ValidationOutput(ValidationResult vr) {
        this.validationResult = vr;
    }
}