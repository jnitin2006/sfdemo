/**
 * Test class for DependencyGraph.
 * Covers: node/edge operations, topological sorting, cycle detection, and edge queries.
 */
@IsTest
private class DependencyGraphTest {

    @IsTest
    static void testAddNodeAndContains() {
        DependencyGraph graph = new DependencyGraph();

        Account acc = new Account(Name = 'Test');
        graph.addNode(acc);

        Assert.isTrue(graph.containsNode(acc), 'Node should exist after adding.');
        Assert.isFalse(graph.isEmpty(), 'Graph should not be empty after adding a node.');
    }

    @IsTest
    static void testAddNodeIdempotent() {
        DependencyGraph graph = new DependencyGraph();

        Account acc = new Account(Name = 'Test');
        graph.addNode(acc);
        graph.addNode(acc); // same object again

        // Should not throw or create duplicate nodes
        List<Object> sorted = graph.getSortedNodes();
        Assert.areEqual(1, sorted.size(), 'Duplicate addNode should not create extra nodes.');
    }

    @IsTest
    static void testIsEmptyOnNewGraph() {
        DependencyGraph graph = new DependencyGraph();
        Assert.isTrue(graph.isEmpty(), 'New graph should be empty.');
    }

    @IsTest
    static void testAddEdgeWithValue() {
        DependencyGraph graph = new DependencyGraph();

        Account acc = new Account(Name = 'Parent');
        Contact con = new Contact(LastName = 'Child');

        graph.addEdge(acc, con, Contact.AccountId);

        Assert.isTrue(graph.containsNode(acc), 'Source should be a node.');
        Assert.isTrue(graph.containsNode(con), 'Target should be a node.');
        Assert.isTrue(graph.containsEdge(acc, con, Contact.AccountId), 'Edge should exist.');
    }

    @IsTest
    static void testAddEdgeWithoutValue() {
        DependencyGraph graph = new DependencyGraph();

        Account a = new Account(Name = 'A');
        Account b = new Account(Name = 'B');

        graph.addEdge(a, b);

        Assert.isTrue(graph.containsEdge(a, b, null), 'Edge with null value should exist.');
    }

    @IsTest
    static void testContainsEdgeReturnsFalseForMissing() {
        DependencyGraph graph = new DependencyGraph();

        Account a = new Account(Name = 'A');
        Account b = new Account(Name = 'B');
        Account c = new Account(Name = 'C');

        graph.addEdge(a, b);

        Assert.isFalse(graph.containsEdge(a, c, null), 'Should not find edge to unrelated node.');
        Assert.isFalse(graph.containsEdge(b, a, null), 'Should not find reversed edge.');
    }

    @IsTest
    static void testGetSortedNodesSimpleChain() {
        DependencyGraph graph = new DependencyGraph();

        Account a = new Account(Name = 'A');
        Account b = new Account(Name = 'B');
        Account c = new Account(Name = 'C');

        // A -> B -> C (A must come first)
        graph.addEdge(a, b);
        graph.addEdge(b, c);

        List<Object> sorted = graph.getSortedNodes();

        Assert.areEqual(3, sorted.size(), 'Should have 3 nodes.');

        // A must appear before B, B before C
        Integer posA = sorted.indexOf(a);
        Integer posB = sorted.indexOf(b);
        Integer posC = sorted.indexOf(c);

        Assert.isTrue(posA < posB, 'A should come before B.');
        Assert.isTrue(posB < posC, 'B should come before C.');
    }

    @IsTest
    static void testGetSortedNodesIndependentNodes() {
        DependencyGraph graph = new DependencyGraph();

        Account a = new Account(Name = 'A');
        Account b = new Account(Name = 'B');

        graph.addNode(a);
        graph.addNode(b);

        List<Object> sorted = graph.getSortedNodes();
        Assert.areEqual(2, sorted.size(), 'Both independent nodes should appear.');
    }

    @IsTest
    static void testCycleDetection() {
        DependencyGraph graph = new DependencyGraph();

        Account a = new Account(Name = 'A');
        Account b = new Account(Name = 'B');

        graph.addEdge(a, b);
        graph.addEdge(b, a); // creates a cycle

        try {
            graph.getSortedNodes();
            Assert.fail('Should have thrown GraphException for cycle.');
        } catch (DependencyGraph.GraphException e) {
            Assert.isTrue(e.getMessage().contains('cycle'), 'Error should mention cycle.');
        }
    }

    @IsTest
    static void testGetIncomingEdges() {
        DependencyGraph graph = new DependencyGraph();

        Account parent = new Account(Name = 'Parent');
        Contact child = new Contact(LastName = 'Child');

        graph.addEdge(parent, child, Contact.AccountId);

        List<DependencyGraph.EdgeResult> incoming = graph.getIncomingEdges(child);
        Assert.areEqual(1, incoming.size(), 'Child should have 1 incoming edge.');
        Assert.areEqual(parent, incoming[0].Source, 'Incoming source should be parent.');
        Assert.areEqual(Contact.AccountId, incoming[0].Value, 'Edge value should be the field.');
    }

    @IsTest
    static void testGetOutgoingEdges() {
        DependencyGraph graph = new DependencyGraph();

        Account parent = new Account(Name = 'Parent');
        Contact child = new Contact(LastName = 'Child');

        graph.addEdge(parent, child, Contact.AccountId);

        List<DependencyGraph.EdgeResult> outgoing = graph.getOutgoingEdges(parent);
        Assert.areEqual(1, outgoing.size(), 'Parent should have 1 outgoing edge.');
        Assert.areEqual(child, outgoing[0].Target, 'Outgoing target should be child.');
    }

    @IsTest
    static void testClear() {
        DependencyGraph graph = new DependencyGraph();

        Account a = new Account(Name = 'A');
        graph.addNode(a);

        Assert.isFalse(graph.isEmpty(), 'Should not be empty before clear.');

        graph.clear();

        Assert.isTrue(graph.isEmpty(), 'Should be empty after clear.');
    }

    @IsTest
    static void testNonSObjectNodes() {
        DependencyGraph graph = new DependencyGraph();

        String nodeA = 'NodeA';
        String nodeB = 'NodeB';

        graph.addEdge(nodeA, nodeB);

        Assert.isTrue(graph.containsNode(nodeA), 'String node A should exist.');
        Assert.isTrue(graph.containsNode(nodeB), 'String node B should exist.');

        List<Object> sorted = graph.getSortedNodes();
        Assert.areEqual(2, sorted.size(), 'Should have 2 string nodes.');
    }
}