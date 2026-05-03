/**
 * @class       VINLookupInvocable
 * @description Invocable Apex class that accepts a VIN and returns a flat,
 *              structured result where every object type is its own separate
 *              output list on VINLookupResult. Callers correlate records via
 *              parent-Id fields on each wrapper (same pattern as Salesforce
 *              composite/query APIs).
 *
 * Output structure on VINLookupResult:
 * ─────────────────────────────────────────────────────────────────────────────
 *  vehicleInfo           → VehicleWrapper              (single record)
 *  assets                → List<AssetWrapper>           (Asset fields only)
 *  assetWarranties       → List<AssetWarrantyWrapper>   (AssetWarranty fields only;
 *                                                        assetId links to assets)
 *  warrantyTerms         → List<WarrantyTermWrapper>    (WarrantyTerm fields only;
 *                                                        assetWarrantyIds links back
 *                                                        to assetWarranties — list
 *                                                        because one WarrantyTerm can
 *                                                        be shared by many AssetWarranty
 *                                                        records)
 *  warrantyTermCoverages → List<WarrantyTermCoverageWrapper>
 *                                                        (warrantyTermId links to warrantyTerms)
 *  productCoverages      → List<ProductCoverageWrapper>
 *                                                        (coverageId links to warrantyTermCoverages;
 *                                                         contains PricebookEntry, FaultCode,
 *                                                         LaborCode & CodeSetRelationship lists)
 * ─────────────────────────────────────────────────────────────────────────────
 *
 * Standard Objects used:
 *   Vehicle, Asset, AssetWarranty, WarrantyTerm, WarrantyTermCoverage,
 *   Product2, PricebookEntry, ProductFaultCode, ProductLaborCode, CodeSetRelationship
 */
public without sharing class VINLookupInvocable {

    // =========================================================================
    // INPUT
    // =========================================================================

    public class VINRequest {
        @InvocableVariable(label='VIN' description='Vehicle Identification Number' required=true)
        public String vin;
    }

    // =========================================================================
    // TOP-LEVEL OUTPUT
    // All related objects are separate, flat lists. Use the parent-Id fields
    // on each wrapper to correlate records across lists.
    // =========================================================================

    public class VINLookupResult {

        @InvocableVariable(label='Is Success')
        public Boolean isSuccess;

        @InvocableVariable(label='Error Message')
        public String errorMessage;

        // ── 1. Vehicle ────────────────────────────────────────────────────────
        @InvocableVariable(label='Vehicle Info')
        public VehicleWrapper vehicleInfo;

        // ── 2. Assets (Asset fields only) ─────────────────────────────────────
        @InvocableVariable(label='Assets')
        public List<AssetWrapper> assets;

        // ── 3. Asset Warranties (AssetWarranty fields only) ───────────────────
        //    → link to Asset via AssetWarrantyWrapper.assetId
        @InvocableVariable(label='Asset Warranties')
        public List<AssetWarrantyWrapper> assetWarranties;

        // ── 4. Warranty Terms (WarrantyTerm fields only) ──────────────────────
        //    → link back to AssetWarranty via WarrantyTermWrapper.assetWarrantyIds
        //      (List because one WarrantyTerm can be shared by many AssetWarranty records)
        @InvocableVariable(label='Warranty Terms')
        public List<WarrantyTermWrapper> warrantyTerms;

        // ── 5. Warranty Term Coverages (WarrantyTermCoverage fields only) ─────
        //    → link to WarrantyTerm via WarrantyTermCoverageWrapper.warrantyTermId
        @InvocableVariable(label='Warranty Term Coverages')
        public List<WarrantyTermCoverageWrapper> warrantyTermCoverages;

        // ── 6. Product Coverages (Product + PricebookEntry + FaultCode + LaborCode)
        //    → link to WarrantyTermCoverage via ProductCoverageWrapper.coverageId
        @InvocableVariable(label='Product Coverages')
        public List<ProductCoverageWrapper> productCoverages;

        public VINLookupResult() {
            this.isSuccess             = true;
            this.errorMessage          = '';
            this.assets                = new List<AssetWrapper>();
            this.assetWarranties       = new List<AssetWarrantyWrapper>();
            this.warrantyTerms         = new List<WarrantyTermWrapper>();
            this.warrantyTermCoverages = new List<WarrantyTermCoverageWrapper>();
            this.productCoverages      = new List<ProductCoverageWrapper>();
        }
    }

    // =========================================================================
    // WRAPPER 1 — VEHICLE
    //   Source object : Vehicle
    //   Fields        : Id, Name, EngineNumber, VehicleIdentificationNumber
    // =========================================================================

    public class VehicleWrapper {
        @InvocableVariable(label='Vehicle Id')
        public String vehicleId;

        @InvocableVariable(label='Vehicle Name')
        public String vehicleName;

        @InvocableVariable(label='Engine Number')
        public String engineNumber;

        @InvocableVariable(label='Vehicle Identification Number')
        public String vehicleIdentificationNumber;
    }

    // =========================================================================
    // WRAPPER 2 — ASSET
    //   Source object : Asset
    //   Parent link   : vehicleId (→ VehicleWrapper.vehicleId)
    // =========================================================================

    public class AssetWrapper {
        @InvocableVariable(label='Asset Id')
        public String assetId;

        @InvocableVariable(label='Asset Name')
        public String assetName;

        @InvocableVariable(label='Vehicle Id')           // parent link
        public String vehicleId;

        @InvocableVariable(label='Serial Number')
        public String serialNumber;

        @InvocableVariable(label='Status')
        public String status;

        @InvocableVariable(label='Install Date')
        public Date installDate;

        @InvocableVariable(label='Purchase Date')
        public Date purchaseDate;

        @InvocableVariable(label='Quantity')
        public Decimal quantity;

        @InvocableVariable(label='Product Id')
        public String productId;

        @InvocableVariable(label='Product Name')
        public String productName;

        @InvocableVariable(label='Product Code')
        public String productCode;
        
        @InvocableVariable(label = 'Account Id')
        public string accId;
    }

    // =========================================================================
    // WRAPPER 3 — ASSET WARRANTY
    //   Source object : AssetWarranty
    //   Fields        : AssetWarrantyNumber, ExchangeType, LaborCovered,
    //                   PartsCovered, Pricebook2Id, WarrantyTermId, WarrantyType
    //   Parent link   : assetId (→ AssetWrapper.assetId)
    //
    //   Note: LaborCovered and PartsCovered are Decimal custom fields on this
    //         object (not the standard Boolean fields of the same name).
    // =========================================================================

    public class AssetWarrantyWrapper {
        @InvocableVariable(label='Asset Warranty Id')
        public String assetWarrantyId;

        @InvocableVariable(label='Asset Warranty Number')
        public String assetWarrantyNumber;

        @InvocableVariable(label='Asset Id')             // parent link
        public String assetId;

        @InvocableVariable(label='Exchange Type')
        public String exchangeType;

        @InvocableVariable(label='Labor Covered')
        public Decimal laborCovered;

        @InvocableVariable(label='Parts Covered')
        public Decimal partsCovered;

        @InvocableVariable(label='Pricebook2 Id')
        public String pricebook2Id;

        @InvocableVariable(label='Warranty Term Id')
        public String warrantyTermId;

        @InvocableVariable(label='Warranty Type')
        public String warrantyType;
    }

    // =========================================================================
    // WRAPPER 4 — WARRANTY TERM
    //   Source object : WarrantyTerm
    //   Fields        : WarrantyTermName, WarrantyType, Pricebook2Id,
    //                   WarrantyUnitOfTime, UsageCovered
    //   Parent link   : assetWarrantyIds (→ AssetWarrantyWrapper.assetWarrantyId)
    //
    //   FIX: assetWarrantyId was a single String. Changed to List<String> because
    //        one WarrantyTerm record can be referenced by multiple AssetWarranty
    //        records. A Map<Id,Id> would silently drop all but the last entry.
    // =========================================================================

    public class WarrantyTermWrapper {
        @InvocableVariable(label='Warranty Term Id')
        public String warrantyTermId;

        @InvocableVariable(label='Warranty Term Name')
        public String warrantyTermName;

        @InvocableVariable(label='Asset Warranty Ids')   // parent links (FIX: was single String)
        public List<String> assetWarrantyIds;

        @InvocableVariable(label='Warranty Type')
        public String warrantyType;

        @InvocableVariable(label='Pricebook2 Id')
        public String pricebook2Id;

        @InvocableVariable(label='Warranty Unit Of Time')
        public String warrantyUnitOfTime;

        @InvocableVariable(label='Usage Covered')
        public Decimal usageCovered;

        public WarrantyTermWrapper() {
            this.assetWarrantyIds = new List<String>();
        }
    }

    // =========================================================================
    // WRAPPER 5 — WARRANTY TERM COVERAGE
    //   Source object : WarrantyTermCoverage
    //   Fields        : Name, CoveredCodeId, IsExcluded, ProductPartId, WarrantyTermId
    //   Parent link   : warrantyTermId (→ WarrantyTermWrapper.warrantyTermId)
    // =========================================================================

    public class WarrantyTermCoverageWrapper {
        @InvocableVariable(label='Coverage Id')
        public String coverageId;

        @InvocableVariable(label='Coverage Name')
        public String coverageName;

        @InvocableVariable(label='Warranty Term Id')     // parent link
        public String warrantyTermId;

        @InvocableVariable(label='Covered Code Id')
        public String coveredCodeId;

        @InvocableVariable(label='Is Excluded')
        public Boolean isExcluded;

        @InvocableVariable(label='Product Part Id')
        public String productPartId;
    }

    // =========================================================================
    // WRAPPER 6 — PRODUCT COVERAGE
    //   Aggregates Product2, PricebookEntry, FaultCode and LaborCode data
    //   resolved from WarrantyTermCoverage.ProductPartId.
    //   Parent link : coverageId (→ WarrantyTermCoverageWrapper.coverageId)
    // =========================================================================

    public class ProductCoverageWrapper {
        @InvocableVariable(label='Coverage Id')          // parent link
        public String coverageId;

        @InvocableVariable(label='Product Id')
        public String productId;

        @InvocableVariable(label='Product Name')
        public String productName;

        @InvocableVariable(label='Product Code')
        public String productCode;

        @InvocableVariable(label='Pricebook Entries')
        public List<PricebookEntryWrapper> pricebookEntries;

        @InvocableVariable(label='Fault Codes')
        public List<FaultCodeWrapper> faultCodes;

        @InvocableVariable(label='Labor Codes')
        public List<LaborCodeWrapper> laborCodes;

        public ProductCoverageWrapper() {
            this.pricebookEntries = new List<PricebookEntryWrapper>();
            this.faultCodes       = new List<FaultCodeWrapper>();
            this.laborCodes       = new List<LaborCodeWrapper>();
        }
    }

    // =========================================================================
    // WRAPPER — PRICEBOOK ENTRY
    // =========================================================================

    public class PricebookEntryWrapper {
        @InvocableVariable(label='Pricebook Entry Id')
        public String pricebookEntryId;

        @InvocableVariable(label='Pricebook Entry Name')
        public String pricebookEntryName;

        @InvocableVariable(label='Pricebook2 Id')
        public String pricebook2Id;

        @InvocableVariable(label='Pricebook Name')
        public String pricebookName;

        @InvocableVariable(label='Unit Price')
        public Decimal unitPrice;

        @InvocableVariable(label='Currency ISO Code')
        public String currencyIsoCode;

        @InvocableVariable(label='Is Active')
        public Boolean isActive;
    }

    // =========================================================================
    // WRAPPER — FAULT CODE
    //   Source object : ProductFaultCode
    //   Fields        : Id, FaultCodeId, Name, ProductId
    //   Nested        : List<CodeSetRelationshipWrapper>
    // =========================================================================

    public class FaultCodeWrapper {
        @InvocableVariable(label='Product Fault Code Id')
        public String productFaultCodeId;

        @InvocableVariable(label='Fault Code Name')
        public String faultCodeName;

        @InvocableVariable(label='Fault Code Id')
        public String faultCodeId;

        @InvocableVariable(label='Fault Code Set Name')
        public String faultCodeSetName;

        @InvocableVariable(label='Product Id')
        public String productId;

        @InvocableVariable(label='Is Covered Under Warranty')
        public Boolean isCoveredUnderWarranty;

        @InvocableVariable(label='Code Set Relationships')
        public List<CodeSetRelationshipWrapper> codeSetRelationships;

        public FaultCodeWrapper() {
            this.codeSetRelationships = new List<CodeSetRelationshipWrapper>();
        }
    }

    // =========================================================================
    // WRAPPER — LABOR CODE
    //   Source object : ProductLaborCode
    //   Fields        : Id, LaborCodeId, Name, ProductId, EstimatedEffort
    //   Nested        : List<CodeSetRelationshipWrapper>
    // =========================================================================

    public class LaborCodeWrapper {
        @InvocableVariable(label='Product Labor Code Id')
        public String productLaborCodeId;

        @InvocableVariable(label='Labor Code Name')
        public String laborCodeName;

        @InvocableVariable(label='Labor Code Id')
        public String laborCodeId;

        @InvocableVariable(label='Labor Code Set Name')
        public String laborCodeSetName;

        @InvocableVariable(label='Product Id')
        public String productId;

        @InvocableVariable(label='Is Covered Under Warranty')
        public Boolean isCoveredUnderWarranty;

        @InvocableVariable(label='Estimated Effort')
        public Decimal estimatedEffort;

        @InvocableVariable(label='Code Set Relationships')
        public List<CodeSetRelationshipWrapper> codeSetRelationships;

        public LaborCodeWrapper() {
            this.codeSetRelationships = new List<CodeSetRelationshipWrapper>();
        }
    }

    // =========================================================================
    // WRAPPER — CODE SET RELATIONSHIP
    //   Source object : CodeSetRelationship
    //   Fields        : Name, RelatedCodeSetId, CodeSetType, CodeSetId, RelatedCodeSetType
    // =========================================================================

    public class CodeSetRelationshipWrapper {
        @InvocableVariable(label='Code Set Relationship Id')
        public String codeSetRelationshipId;

        @InvocableVariable(label='Name')
        public String name;

        @InvocableVariable(label='Code Set Id')
        public String codeSetId;

        @InvocableVariable(label='Code Set Type')
        public String codeSetType;

        @InvocableVariable(label='Related Code Set Id')
        public String relatedCodeSetId;

        @InvocableVariable(label='Related Code Set Type')
        public String relatedCodeSetType;
    }

    // =========================================================================
    // INVOCABLE METHOD
    // =========================================================================

    @InvocableMethod(
        label       = 'VIN Lookup – Vehicle, Asset & Warranty Details'
        description = 'Returns flat, separate output lists for Vehicle, Asset, AssetWarranty, WarrantyTerm, WarrantyTermCoverage and ProductCoverage (with PricebookEntry, FaultCode, LaborCode, CodeSetRelationship) for a given VIN.'
        category    = 'Vehicle'
    )
    public static List<VINLookupResult> lookupByVIN(List<VINRequest> requests) {
        List<VINLookupResult> results = new List<VINLookupResult>();
        for (VINRequest req : requests) {
            VINLookupResult result;
            try {
                result = processVIN(req.vin);
            } catch (Exception ex) {
                result              = new VINLookupResult();
                result.isSuccess    = false;
                result.errorMessage = ex.getTypeName()
                    + ': ' + ex.getMessage()
                    + ' | Line: ' + ex.getLineNumber()
                    + ' | Stack: ' + ex.getStackTraceString();
                System.debug(LoggingLevel.ERROR, result.errorMessage);
            }
            results.add(result);
        }
        return results;
    }

    // =========================================================================
    // PRIVATE: processVIN — all SOQL outside loops, Map-based assembly
    // =========================================================================

    private static VINLookupResult processVIN(String vin) {

        VINLookupResult result = new VINLookupResult();

        // Guard: blank VIN
        if (String.isBlank(vin)) {
            result.isSuccess    = false;
            result.errorMessage = 'VIN cannot be blank.';
            return result;
        }

        // ── 1. Vehicle ────────────────────────────────────────────────────────
        List<Vehicle> vehicles = [
            SELECT  Id,
                    Name,
                    EngineNumber,
                    VehicleIdentificationNumber
            FROM    Vehicle
            WHERE   VehicleIdentificationNumber = :vin
            LIMIT   1
        ];

        if (vehicles.isEmpty()) {
            result.isSuccess    = false;
            result.errorMessage = 'No Vehicle found for VIN: ' + vin;
            return result;
        }

        Vehicle v                      = vehicles[0];
        VehicleWrapper vw              = new VehicleWrapper();
        vw.vehicleId                   = v.Id;
        vw.vehicleName                 = v.Name;
        vw.engineNumber                = v.EngineNumber;
        vw.vehicleIdentificationNumber = v.VehicleIdentificationNumber;
        result.vehicleInfo             = vw;

        // ── 2. Assets ─────────────────────────────────────────────────────────
        List<Asset> assets = [
            SELECT  Id,
                    Name,
                    VehicleId,
                    SerialNumber,
                    Status,
                    InstallDate,
                    PurchaseDate,
                    Quantity,
                    Product2Id,
                    Product2.Name,
            		AccountId,
                    Product2.ProductCode
            FROM    Asset
            WHERE   VehicleId = :v.Id
        ];

        if (assets.isEmpty()) {
            return result;
        }

        Set<Id> assetIds       = new Set<Id>();
        // Collect ALL product Ids from assets — not just those appearing in
        // WarrantyTermCoverage — so every fault/labor code for the product is
        // fetched and we can flag whether each one is warranty-covered or not.
        Set<Id> assetProductIds = new Set<Id>();

        for (Asset a : assets) {
            AssetWrapper assetWrap  = new AssetWrapper();
            assetWrap.assetId       = a.Id;
            assetWrap.assetName     = a.Name;
            assetWrap.vehicleId     = a.VehicleId;
            assetWrap.serialNumber  = a.SerialNumber;
            assetWrap.status        = a.Status;
            assetWrap.installDate   = a.InstallDate;
            assetWrap.purchaseDate  = a.PurchaseDate;
            assetWrap.quantity      = a.Quantity;
            assetWrap.accId 		= a.AccountId;
            if (a.Product2Id != null) {
                assetWrap.productId   = a.Product2Id;
                assetWrap.productName = a.Product2.Name;
                assetWrap.productCode = a.Product2.ProductCode;
                assetProductIds.add(a.Product2Id);
            }
            result.assets.add(assetWrap);
            assetIds.add(a.Id);
        }

        // ── 3. AssetWarranty ──────────────────────────────────────────────────
        //    Confirmed chain (FieldDefinition query + Apex log):
        //      AssetWarranty.WarrantyTermId  →  WarrantyTerm.Id   (direct lookup)
        //      WarrantyTerm.Id               →  WarrantyTermCoverage.WarrantyTermId (reverse)
        List<AssetWarranty> assetWarranties = [
            SELECT  Id,
                    AssetWarrantyNumber,
                    AssetId,
                    ExchangeType,
                    LaborCovered,
                    PartsCovered,
                    Pricebook2Id,
                    WarrantyTermId,
                    WarrantyType
            FROM    AssetWarranty
            WHERE   AssetId IN :assetIds
        ];

        // Collect the WarrantyTerm Ids directly from AssetWarranty.WarrantyTermId.
        // Also build a Map<WarrantyTermId, List<AssetWarrantyId>> so that multiple
        // AssetWarranty records sharing one WarrantyTerm are all captured.
        Set<Id> warrantyTermIds = new Set<Id>();
        Map<Id, List<Id>> warrantyTermToAssetWarrantyIds = new Map<Id, List<Id>>();

        for (AssetWarranty aw : assetWarranties) {
            AssetWarrantyWrapper aww = new AssetWarrantyWrapper();
            aww.assetWarrantyId      = aw.Id;
            aww.assetWarrantyNumber  = aw.AssetWarrantyNumber;
            aww.assetId              = aw.AssetId;
            aww.exchangeType         = aw.ExchangeType;
            aww.laborCovered         = aw.LaborCovered;
            aww.partsCovered         = aw.PartsCovered;
            aww.pricebook2Id         = aw.Pricebook2Id;
            aww.warrantyTermId       = aw.WarrantyTermId;
            aww.warrantyType         = aw.WarrantyType;
            result.assetWarranties.add(aww);

            if (aw.WarrantyTermId != null) {
                warrantyTermIds.add(aw.WarrantyTermId);
                if (!warrantyTermToAssetWarrantyIds.containsKey(aw.WarrantyTermId)) {
                    warrantyTermToAssetWarrantyIds.put(aw.WarrantyTermId, new List<Id>());
                }
                warrantyTermToAssetWarrantyIds.get(aw.WarrantyTermId).add(aw.Id);
            }
        }

        System.debug('warrantyTermIds collected: ' + warrantyTermIds.size());

        if (warrantyTermIds.isEmpty()) {
            return result;
        }

        // ── 4. WarrantyTerm ───────────────────────────────────────────────────
        //    AssetWarranty.WarrantyTermId is a direct lookup to WarrantyTerm.Id.
        //    Query WarrantyTerm using those Ids.
        Map<Id, WarrantyTerm> warrantyTermMap = new Map<Id, WarrantyTerm>();
        for (WarrantyTerm wt : [
            SELECT  Id,
                    WarrantyTermName,
                    WarrantyType,
                    Pricebook2Id,
                    WarrantyUnitOfTime,
                    UsageCovered
            FROM    WarrantyTerm
            WHERE   Id IN :warrantyTermIds
        ]) {
            warrantyTermMap.put(wt.Id, wt);
        }

        System.debug('WarrantyTerm records found: ' + warrantyTermMap.size());

        if (warrantyTermMap.isEmpty()) {
            return result;
        }

        // Build WarrantyTermWrapper for each WarrantyTerm.
        // Populate assetWarrantyIds using the reverse map built above.
        Map<Id, WarrantyTermWrapper> wtWrapperByTermId = new Map<Id, WarrantyTermWrapper>();
        for (WarrantyTerm wt : warrantyTermMap.values()) {
            WarrantyTermWrapper wtw = new WarrantyTermWrapper();
            wtw.warrantyTermId     = wt.Id;
            wtw.warrantyTermName   = wt.WarrantyTermName;
            wtw.warrantyType       = wt.WarrantyType;
            wtw.pricebook2Id       = wt.Pricebook2Id;
            wtw.warrantyUnitOfTime = wt.WarrantyUnitOfTime;
            wtw.usageCovered       = wt.UsageCovered;
            // Populate all AssetWarranty Ids that point to this WarrantyTerm
            if (warrantyTermToAssetWarrantyIds.containsKey(wt.Id)) {
                for (Id awId : warrantyTermToAssetWarrantyIds.get(wt.Id)) {
                    wtw.assetWarrantyIds.add(awId);
                }
            }
            wtWrapperByTermId.put(wt.Id, wtw);
            result.warrantyTerms.add(wtw);
        }

        // ── 5. WarrantyTermCoverage ───────────────────────────────────────────
        //    WarrantyTermCoverage.WarrantyTermId is the lookup back to WarrantyTerm.
        //    Query WHERE WarrantyTermId IN :warrantyTermMap.keySet()
        //    (NOT WHERE Id IN — that was the bug: we were filtering by WT Ids
        //     against the WTC Id field, which always returns 0 rows.)
        Set<Id> productPartIds = new Set<Id>();

        List<WarrantyTermCoverage> wtcList = [
            SELECT  Id,
                    Name,
                    CoveredCodeId,
                    IsExcluded,
                    ProductPartId,
                    WarrantyTermId
            FROM    WarrantyTermCoverage
            WHERE   WarrantyTermId IN :warrantyTermMap.keySet()
        ];

        System.debug('WarrantyTermCoverage records found: ' + wtcList.size());

        // coveredCodeIds: the set of FaultCodeId / LaborCodeId values that are
        // explicitly covered by at least one WarrantyTermCoverage record.
        // WarrantyTermCoverage.CoveredCodeId points to the specific CodeSet record
        // (fault or labor code) that is covered.
        Set<Id> coveredCodeIds = new Set<Id>();

        for (WarrantyTermCoverage wtc : wtcList) {
            WarrantyTermCoverageWrapper wtcw = new WarrantyTermCoverageWrapper();
            wtcw.coverageId     = wtc.Id;
            wtcw.coverageName   = wtc.Name;
            wtcw.warrantyTermId = wtc.WarrantyTermId;   // → WarrantyTermWrapper
            wtcw.coveredCodeId  = wtc.CoveredCodeId;
            wtcw.isExcluded     = wtc.IsExcluded;
            wtcw.productPartId  = wtc.ProductPartId;
            result.warrantyTermCoverages.add(wtcw);

            if (wtc.ProductPartId != null) {
                productPartIds.add(wtc.ProductPartId);
            }
            if (wtc.CoveredCodeId != null) {
                coveredCodeIds.add(wtc.CoveredCodeId);
            }
        }

        // Merge: use all asset product Ids so codes are fetched for every
        // product on the asset, even if it has no WarrantyTermCoverage entry.
        productPartIds.addAll(assetProductIds);

        System.debug('warrantyTerms built: '        + result.warrantyTerms.size());
        System.debug('warrantyTermCoverages built: ' + result.warrantyTermCoverages.size());
        System.debug('productPartIds collected: '    + productPartIds.size());
        System.debug('coveredCodeIds collected: '    + coveredCodeIds.size());

        if (productPartIds.isEmpty()) {
            return result;
        }

        // ── 6. Product2 ───────────────────────────────────────────────────────
        Map<Id, Product2> productMap = new Map<Id, Product2>(
            [SELECT Id, Name, ProductCode FROM Product2 WHERE Id IN :productPartIds]
        );

        // ── 7. PricebookEntry keyed by Product2Id ─────────────────────────────
        Map<Id, List<PricebookEntry>> pbeByProductId = new Map<Id, List<PricebookEntry>>();
        for (PricebookEntry pbe : [
            SELECT  Id,
                    Name,
                    Product2Id,
                    Pricebook2Id,
                    Pricebook2.Name,
                    UnitPrice,
                    CurrencyIsoCode,
                    IsActive
            FROM    PricebookEntry
            WHERE   Product2Id IN :productPartIds
              AND   IsActive    = TRUE
        ]) {
            if (!pbeByProductId.containsKey(pbe.Product2Id)) {
                pbeByProductId.put(pbe.Product2Id, new List<PricebookEntry>());
            }
            pbeByProductId.get(pbe.Product2Id).add(pbe);
        }

        // ── 8. ProductFaultCode keyed by ProductId ────────────────────────────
        Map<Id, List<ProductFaultCode>> faultCodesByProductId =
            new Map<Id, List<ProductFaultCode>>();
        Set<Id> faultCodeRecordIds = new Set<Id>();

        for (ProductFaultCode pfc : [
            SELECT  Id,
                    Name,
                    FaultCodeId,
                    FaultCode.Name,
                    ProductId
            FROM    ProductFaultCode
            WHERE   ProductId IN :productPartIds
        ]) {
            if (!faultCodesByProductId.containsKey(pfc.ProductId)) {
                faultCodesByProductId.put(pfc.ProductId, new List<ProductFaultCode>());
            }
            faultCodesByProductId.get(pfc.ProductId).add(pfc);
            faultCodeRecordIds.add(pfc.Id);
        }

        // ── 9. ProductLaborCode keyed by ProductId ────────────────────────────
        Map<Id, List<ProductLaborCode>> laborCodesByProductId =
            new Map<Id, List<ProductLaborCode>>();
        Set<Id> laborCodeRecordIds = new Set<Id>();

        for (ProductLaborCode plc : [
            SELECT  Id,
                    Name,
                    LaborCodeId,
                    LaborCode.Name,
                    ProductId,
                    EstimatedEffort
            FROM    ProductLaborCode
            WHERE   ProductId IN :productPartIds
        ]) {
            if (!laborCodesByProductId.containsKey(plc.ProductId)) {
                laborCodesByProductId.put(plc.ProductId, new List<ProductLaborCode>());
            }
            laborCodesByProductId.get(plc.ProductId).add(plc);
            laborCodeRecordIds.add(plc.Id);
        }

        // ── 10. CodeSetRelationship ───────────────────────────────────────────
        //    CodeSetId = the ProductFaultCode or ProductLaborCode record Id
        Map<Id, List<CodeSetRelationship>> codeSetRelsByCodeSetId =
            new Map<Id, List<CodeSetRelationship>>();

        Set<Id> allCodeIds = new Set<Id>();
        allCodeIds.addAll(faultCodeRecordIds);
        allCodeIds.addAll(laborCodeRecordIds);

        if (!allCodeIds.isEmpty()) {
            for (CodeSetRelationship csr : [
                SELECT  Id,
                        Name,
                        CodeSetId,
                        CodeSetType,
                        RelatedCodeSetId,
                        RelatedCodeSetType
                FROM    CodeSetRelationship
                WHERE   CodeSetId IN :allCodeIds
            ]) {
                if (!codeSetRelsByCodeSetId.containsKey(csr.CodeSetId)) {
                    codeSetRelsByCodeSetId.put(csr.CodeSetId, new List<CodeSetRelationship>());
                }
                codeSetRelsByCodeSetId.get(csr.CodeSetId).add(csr);
            }
        }

        // ── 11. Build ProductCoverageWrapper — one per unique product ───────────
        //
        //    CHANGE: previously one wrapper was created per WarrantyTermCoverage
        //    record, meaning only warranty-covered products appeared and codes
        //    could be duplicated across multiple coverage entries.
        //
        //    Now: one wrapper per unique product across ALL products on the asset
        //    (productPartIds = covered products ∪ all asset products). Every fault
        //    code and labor code for that product is included.
        //
        //    isCoveredUnderWarranty is set by checking whether the code's
        //    FaultCodeId / LaborCodeId appears in coveredCodeIds — the set of
        //    CoveredCodeId values collected from WarrantyTermCoverage records.
        //
        //    coverageId on the wrapper is the WarrantyTermCoverage Id for that
        //    product if one exists, or null if the product has no coverage record.

        // Build a map: productId → coverageId (first matching WTC record)
        Map<Id, String> productToCoverageId = new Map<Id, String>();
        for (WarrantyTermCoverageWrapper wtcw : result.warrantyTermCoverages) {
            if (wtcw.productPartId != null && !productToCoverageId.containsKey(wtcw.productPartId)) {
                productToCoverageId.put(wtcw.productPartId, wtcw.coverageId);
            }
        }

        // Deduplicate: track which products have already been added
        Set<Id> processedProductIds = new Set<Id>();

        for (Id prodId : productPartIds) {

            if (processedProductIds.contains(prodId)) {
                continue;
            }
            processedProductIds.add(prodId);

            ProductCoverageWrapper pcw = new ProductCoverageWrapper();
            // Link to the WarrantyTermCoverage for this product if one exists
            pcw.coverageId = productToCoverageId.get(prodId);

            // Product2
            if (productMap.containsKey(prodId)) {
                Product2 prod   = productMap.get(prodId);
                pcw.productId   = prod.Id;
                pcw.productName = prod.Name;
                pcw.productCode = prod.ProductCode;
            }

            // PricebookEntries
            if (pbeByProductId.containsKey(prodId)) {
                for (PricebookEntry pbe : pbeByProductId.get(prodId)) {
                    PricebookEntryWrapper pbew = new PricebookEntryWrapper();
                    pbew.pricebookEntryId      = pbe.Id;
                    pbew.pricebookEntryName    = pbe.Name;
                    pbew.pricebook2Id          = pbe.Pricebook2Id;
                    pbew.pricebookName         = pbe.Pricebook2.Name;
                    pbew.unitPrice             = pbe.UnitPrice;
                    pbew.currencyIsoCode       = pbe.CurrencyIsoCode;
                    pbew.isActive              = pbe.IsActive;
                    pcw.pricebookEntries.add(pbew);
                }
            }

            // ALL ProductFaultCodes for this product.
            // isCoveredUnderWarranty = true if FaultCodeId appears in coveredCodeIds
            // (i.e. a WarrantyTermCoverage.CoveredCodeId points to that CodeSet record).
            if (faultCodesByProductId.containsKey(prodId)) {
                for (ProductFaultCode pfc : faultCodesByProductId.get(prodId)) {
                    FaultCodeWrapper fcw        = new FaultCodeWrapper();
                    fcw.productFaultCodeId      = pfc.Id;
                    fcw.faultCodeName           = pfc.Name;
                    fcw.faultCodeId             = pfc.FaultCodeId;
                    fcw.faultCodeSetName        = pfc.FaultCode != null ? pfc.FaultCode.Name : null;
                    fcw.productId               = pfc.ProductId;
                    fcw.isCoveredUnderWarranty  = coveredCodeIds.contains(pfc.FaultCodeId);
                    if (codeSetRelsByCodeSetId.containsKey(pfc.Id)) {
                        for (CodeSetRelationship csr : codeSetRelsByCodeSetId.get(pfc.Id)) {
                            fcw.codeSetRelationships.add(buildCSRWrapper(csr));
                        }
                    }
                    pcw.faultCodes.add(fcw);
                }
            }

            // ALL ProductLaborCodes for this product.
            // isCoveredUnderWarranty = true if LaborCodeId appears in coveredCodeIds.
            if (laborCodesByProductId.containsKey(prodId)) {
                for (ProductLaborCode plc : laborCodesByProductId.get(prodId)) {
                    LaborCodeWrapper lcw        = new LaborCodeWrapper();
                    lcw.productLaborCodeId      = plc.Id;
                    lcw.laborCodeName           = plc.Name;
                    lcw.laborCodeId             = plc.LaborCodeId;
                    lcw.laborCodeSetName        = plc.LaborCode != null ? plc.LaborCode.Name : null;
                    lcw.productId               = plc.ProductId;
                    lcw.isCoveredUnderWarranty  = coveredCodeIds.contains(plc.LaborCodeId);
                    lcw.estimatedEffort         = plc.EstimatedEffort;
                    if (codeSetRelsByCodeSetId.containsKey(plc.Id)) {
                        for (CodeSetRelationship csr : codeSetRelsByCodeSetId.get(plc.Id)) {
                            lcw.codeSetRelationships.add(buildCSRWrapper(csr));
                        }
                    }
                    pcw.laborCodes.add(lcw);
                }
            }

            result.productCoverages.add(pcw);
        }

        return result;
    }

    // =========================================================================
    // PRIVATE HELPER: buildCSRWrapper
    // =========================================================================

    private static CodeSetRelationshipWrapper buildCSRWrapper(CodeSetRelationship csr) {
        CodeSetRelationshipWrapper csrw = new CodeSetRelationshipWrapper();
        csrw.codeSetRelationshipId  = csr.Id;
        csrw.name                   = csr.Name;
        csrw.codeSetId              = csr.CodeSetId;
        csrw.codeSetType            = csr.CodeSetType;
        csrw.relatedCodeSetId       = csr.RelatedCodeSetId;
        csrw.relatedCodeSetType     = csr.RelatedCodeSetType;
        return csrw;
    }
}