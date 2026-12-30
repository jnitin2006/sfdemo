/**
 * Shared test data for the order fulfillment and inventory tests (CRM-TEST-004).
 * New fields have no field-level security until permission sets are assigned, so data is written and
 * read in system mode.
 */
@IsTest
public class OrderFulfillmentTestData {

    public static Schema.Location warehouse(String name) {
        Schema.Location location = new Schema.Location(Name = name, LocationType = 'Warehouse');
        insert as system location;
        return location;
    }

    /** Creates active products with standard price book entries. */
    public static List<PricebookEntry> products(Integer count, String prefix) {
        List<Product2> products = new List<Product2>();
        for (Integer i = 0; i < count; i++) {
            products.add(new Product2(Name = prefix + ' ' + i, IsActive = true));
        }
        insert as system products;
        List<PricebookEntry> entries = new List<PricebookEntry>();
        for (Product2 product : products) {
            entries.add(new PricebookEntry(
                Pricebook2Id = Test.getStandardPricebookId(), Product2Id = product.Id, UnitPrice = 10, IsActive = true
            ));
        }
        insert as system entries;
        return entries;
    }

    public static Inventory__c inventory(Id productId, Id locationId, Decimal total, Decimal reserved) {
        return new Inventory__c(Product__c = productId, Location__c = locationId, Total_Quantity__c = total, Reserved_Quantity__c = reserved);
    }

    public static Account account() {
        Account account = new Account(Name = 'Fulfillment Test Account');
        insert as system account;
        return account;
    }

    public static Order draftOrder(Id accountId, Id warehouseId) {
        return new Order(
            AccountId = accountId, EffectiveDate = Date.today(), Status = 'Draft',
            Pricebook2Id = Test.getStandardPricebookId(), Warehouse__c = warehouseId
        );
    }

    public static OrderItem item(Id orderId, PricebookEntry entry, Decimal quantity) {
        return new OrderItem(OrderId = orderId, PricebookEntryId = entry.Id, Quantity = quantity, UnitPrice = entry.UnitPrice);
    }

    /** Creates a Draft order at the warehouse holding the given products and quantities. */
    public static Order orderWith(Id accountId, Id warehouseId, List<PricebookEntry> entries, List<Decimal> quantities) {
        Order record = draftOrder(accountId, warehouseId);
        insert as system record;
        List<OrderItem> items = new List<OrderItem>();
        for (Integer i = 0; i < entries.size(); i++) {
            items.add(item(record.Id, entries[i], quantities[i]));
        }
        insert as system items;
        return record;
    }

    public static void setStatus(Id orderId, String status) {
        update as system new Order(Id = orderId, Status = status);
    }

    public static Order reload(Id orderId) {
        return [SELECT Id, Status, Fulfillment_Status__c FROM Order WHERE Id = :orderId WITH SYSTEM_MODE];
    }

    public static Inventory__c reloadInventory(Id inventoryId) {
        return [
            SELECT Id, Total_Quantity__c, Reserved_Quantity__c, Available_Quantity__c
            FROM Inventory__c WHERE Id = :inventoryId WITH SYSTEM_MODE
        ];
    }

    public static List<Inventory_Reservation__c> reservations(Id orderId) {
        return [
            SELECT Id, Status__c, Quantity__c, Inventory__c, Product__c, Order_Product__c, Released_Date__c
            FROM Inventory_Reservation__c WHERE Order__c = :orderId WITH SYSTEM_MODE ORDER BY CreatedDate, Id
        ];
    }

    public static List<Shipment__c> shipments(Id orderId) {
        return [SELECT Id, Status__c FROM Shipment__c WHERE Order__c = :orderId WITH SYSTEM_MODE];
    }

    public static List<OrderItem> items(Id orderId) {
        return [SELECT Id, Quantity, Quantity_Shipped__c, Product2Id FROM OrderItem WHERE OrderId = :orderId WITH SYSTEM_MODE ORDER BY Id];
    }
}
