/**
 * @description Test class for VehicleQueryInvocable
 * 
 * @author Salesforce
 * @date 2026
 */
@isTest
private class VehicleQueryInvocableTest {
    
    /**
     * @description Test setup method to create test data
     */
    @TestSetup
    static void setupTestData() {
        // Create test vehicles
        List<Vehicle__c> testVehicles = new List<Vehicle__c>();
        
        testVehicles.add(new Vehicle__c(
            Name = 'Test Vehicle 1',
            Vehicle_Number__c = 'VN001',
            Engine_Number__c = 'EN001'
        ));
        
        testVehicles.add(new Vehicle__c(
            Name = 'Test Vehicle 2',
            Vehicle_Number__c = 'VN002',
            Engine_Number__c = 'EN002'
        ));
        
        testVehicles.add(new Vehicle__c(
            Name = 'Test Vehicle 3',
            Vehicle_Number__c = 'VN003',
            Engine_Number__c = 'EN003'
        ));
        
        insert testVehicles;
    }
    
    /**
     * @description Test successful vehicle query
     */
    @isTest
    static void testGetVehicleDetails_Success() {
        // Given
        VehicleQueryInvocable.VehicleRequest request = new VehicleQueryInvocable.VehicleRequest();
        request.vehicleNumber = 'VN001';
        List<VehicleQueryInvocable.VehicleRequest> requests = new List<VehicleQueryInvocable.VehicleRequest>{request};
        
        // When
        Test.startTest();
        List<VehicleQueryInvocable.VehicleResult> results = VehicleQueryInvocable.getVehicleDetails(requests);
        Test.stopTest();
        
        // Then
        System.assertEquals(1, results.size(), 'Should return one result');
        VehicleQueryInvocable.VehicleResult result = results[0];
        System.assertEquals(true, result.success, 'Query should be successful');
        System.assertEquals('Test Vehicle 1', result.name, 'Name should match');
        System.assertEquals('VN001', result.vehicleNumber, 'Vehicle number should match');
        System.assertEquals('EN001', result.engineNumber, 'Engine number should match');
        System.assertEquals(null, result.errorMessage, 'Should not have error message');
    }
    
    /**
     * @description Test multiple vehicle queries
     */
    @isTest
    static void testGetVehicleDetails_MultipleVehicles() {
        // Given
        List<VehicleQueryInvocable.VehicleRequest> requests = new List<VehicleQueryInvocable.VehicleRequest>();
        
        VehicleQueryInvocable.VehicleRequest request1 = new VehicleQueryInvocable.VehicleRequest();
        request1.vehicleNumber = 'VN001';
        requests.add(request1);
        
        VehicleQueryInvocable.VehicleRequest request2 = new VehicleQueryInvocable.VehicleRequest();
        request2.vehicleNumber = 'VN002';
        requests.add(request2);
        
        // When
        Test.startTest();
        List<VehicleQueryInvocable.VehicleResult> results = VehicleQueryInvocable.getVehicleDetails(requests);
        Test.stopTest();
        
        // Then
        System.assertEquals(2, results.size(), 'Should return two results');
        
        // Check first result
        System.assertEquals(true, results[0].success, 'First query should be successful');
        System.assertEquals('VN001', results[0].vehicleNumber, 'First vehicle number should match');
        
        // Check second result
        System.assertEquals(true, results[1].success, 'Second query should be successful');
        System.assertEquals('VN002', results[1].vehicleNumber, 'Second vehicle number should match');
    }
    
    /**
     * @description Test vehicle not found scenario
     */
    @isTest
    static void testGetVehicleDetails_VehicleNotFound() {
        // Given
        VehicleQueryInvocable.VehicleRequest request = new VehicleQueryInvocable.VehicleRequest();
        request.vehicleNumber = 'VN999'; // Non-existent vehicle
        List<VehicleQueryInvocable.VehicleRequest> requests = new List<VehicleQueryInvocable.VehicleRequest>{request};
        
        // When
        Test.startTest();
        List<VehicleQueryInvocable.VehicleResult> results = VehicleQueryInvocable.getVehicleDetails(requests);
        Test.stopTest();
        
        // Then
        System.assertEquals(1, results.size(), 'Should return one result');
        VehicleQueryInvocable.VehicleResult result = results[0];
        System.assertEquals(false, result.success, 'Query should not be successful');
        System.assertNotEquals(null, result.errorMessage, 'Should have error message');
        System.assert(result.errorMessage.contains('No vehicle found'), 'Error message should indicate vehicle not found');
    }
    
    /**
     * @description Test blank vehicle number scenario
     */
    @isTest
    static void testGetVehicleDetails_BlankVehicleNumber() {
        // Given
        VehicleQueryInvocable.VehicleRequest request = new VehicleQueryInvocable.VehicleRequest();
        request.vehicleNumber = ''; // Blank vehicle number
        List<VehicleQueryInvocable.VehicleRequest> requests = new List<VehicleQueryInvocable.VehicleRequest>{request};
        
        // When
        Test.startTest();
        List<VehicleQueryInvocable.VehicleResult> results = VehicleQueryInvocable.getVehicleDetails(requests);
        Test.stopTest();
        
        // Then
        System.assertEquals(1, results.size(), 'Should return one result');
        VehicleQueryInvocable.VehicleResult result = results[0];
        System.assertEquals(false, result.success, 'Query should not be successful');
        System.assertNotEquals(null, result.errorMessage, 'Should have error message');
        System.assert(result.errorMessage.contains('required'), 'Error message should indicate required field');
    }
    
    /**
     * @description Test null vehicle number scenario
     */
    @isTest
    static void testGetVehicleDetails_NullVehicleNumber() {
        // Given
        VehicleQueryInvocable.VehicleRequest request = new VehicleQueryInvocable.VehicleRequest();
        request.vehicleNumber = null; // Null vehicle number
        List<VehicleQueryInvocable.VehicleRequest> requests = new List<VehicleQueryInvocable.VehicleRequest>{request};
        
        // When
        Test.startTest();
        List<VehicleQueryInvocable.VehicleResult> results = VehicleQueryInvocable.getVehicleDetails(requests);
        Test.stopTest();
        
        // Then
        System.assertEquals(1, results.size(), 'Should return one result');
        VehicleQueryInvocable.VehicleResult result = results[0];
        System.assertEquals(false, result.success, 'Query should not be successful');
        System.assertNotEquals(null, result.errorMessage, 'Should have error message');
    }
    
    /**
     * @description Test mixed success and failure scenarios
     */
    @isTest
    static void testGetVehicleDetails_MixedResults() {
        // Given
        List<VehicleQueryInvocable.VehicleRequest> requests = new List<VehicleQueryInvocable.VehicleRequest>();
        
        VehicleQueryInvocable.VehicleRequest request1 = new VehicleQueryInvocable.VehicleRequest();
        request1.vehicleNumber = 'VN001'; // Valid
        requests.add(request1);
        
        VehicleQueryInvocable.VehicleRequest request2 = new VehicleQueryInvocable.VehicleRequest();
        request2.vehicleNumber = 'VN999'; // Invalid
        requests.add(request2);
        
        VehicleQueryInvocable.VehicleRequest request3 = new VehicleQueryInvocable.VehicleRequest();
        request3.vehicleNumber = 'VN003'; // Valid
        requests.add(request3);
        
        // When
        Test.startTest();
        List<VehicleQueryInvocable.VehicleResult> results = VehicleQueryInvocable.getVehicleDetails(requests);
        Test.stopTest();
        
        // Then
        System.assertEquals(3, results.size(), 'Should return three results');
        System.assertEquals(true, results[0].success, 'First query should succeed');
        System.assertEquals(false, results[1].success, 'Second query should fail');
        System.assertEquals(true, results[2].success, 'Third query should succeed');
    }
}