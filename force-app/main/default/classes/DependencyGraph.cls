/**
 * A directed acyclic graph (DAG) for tracking dependencies between objects.
 *
 * Used by SObjectUnitOfWork to determine DML execution order:
 *  - If Record B depends on Record A (e.g., B has a lookup to A),
 *    the graph ensures A is inserted/updated before B.
 *  - Detects circular dependencies and throws GraphException.
 *
 * Supports:
 *  - Arbitrary objects as nodes (not just SObjects)
 *  - Multiple edges between the same nodes (with distinct edge values)
 *  - Topological sorting for execution ordering
 *  - Edge values (used to carry the lookup field reference)
 *
 * Example flow in the UoW:
 *   graph.addNode(parentAccount);
 *   graph.addNode(childContact);
 *   graph.addEdge(parentAccount, childContact, Contact.AccountId);
 *   // getSortedNodes() returns [parentAccount, childContact]
 */
public class DependencyGraph {

    public class GraphException extends Exception {}

    /** Public read-only wrapper exposing edge data (source node, target node, edge value). */
    public class EdgeResult {
        public final Object Source;
        public final Object Target;
        public final Object Value;
        
        private EdgeResult(Edge edge) {
            this.Source = edge.Source.Value;
            this.Target = edge.Target.Value;
            this.Value = edge.Value;
        }
    }

    // =========================================================================
    // INTERNAL: Node and Edge wrappers
    // These use identity-based equality (=== operator) rather than value equality
    // so that two SObject instances with the same field values are still treated
    // as distinct nodes if they are different objects in memory.
    // =========================================================================

    private class Node {
        public final Object Value;
        private final Integer identityHash;
        
        public Node(Object obj, Integer identityHash) {
            this.Value = obj;
            this.identityHash = identityHash;
        }

        public Integer hashCode() {
            return identityHash;
        }

        public Boolean equals(Object other) {
            // Reference equality: same object instance in memory
            return other != null && Value === ((Node)other).Value;
        }
    }

    private class Edge {
        public final Node Source;
        public final Node Target;
        public final Object Value;

        public Edge(Node source, Node target, Object edgeValue) {
            System.assert(source != null, 'Edge source cannot be null.');
            System.assert(target != null, 'Edge target cannot be null.');
            this.Source = source;
            this.Target = target;
            this.Value = edgeValue;
        }

        public Integer hashCode() {
            Integer result = Value != null ? Value.hashCode() : 0;
            result = (31 * result) ^ Source.hashCode();
            result = (31 * result) ^ Target.hashCode();
            return result;
        }

        public Boolean equals(Object obj) {
            if (obj == null || !(obj instanceof Edge)) return false;
            Edge other = (Edge)obj;
            return Source === other.Source
                && Target === other.Target
                && Value == other.Value;
        }
    }

    // =========================================================================
    // STATE
    // =========================================================================

    private Integer hashSequence = 1;
    private Map<Object, List<Node>> identityBucketMap = new Map<Object, List<Node>>();
    private final Map<Node, Set<Edge>> incomingEdges;  // edges pointing TO a node
    private final Map<Node, Set<Edge>> outgoingEdges;  // edges pointing FROM a node
    
    public DependencyGraph() {
        incomingEdges = new Map<Node, Set<Edge>>();
        outgoingEdges = new Map<Node, Set<Edge>>();
    }

    // =========================================================================
    // PUBLIC API
    // =========================================================================

    /** Remove all nodes and edges. */
    public void clear() {
        incomingEdges.clear();
        outgoingEdges.clear();
        identityBucketMap.clear();
    }

    /** True if the graph has no nodes. */
    public Boolean isEmpty() {
        return outgoingEdges.isEmpty();
    }

    /** Add an object as a node. Safe to call multiple times (idempotent). */
    public void addNode(Object obj) {
        addNode(toNode(obj));
    }

    /** Add a directed edge from source to target with an optional value. */
    public void addEdge(Object source, Object target, Object edgeValue) {
        Node sourceNode = toNode(source);
        Node targetNode = toNode(target); 
        addNode(sourceNode);
        addNode(targetNode);
        addEdge(new Edge(sourceNode, targetNode, edgeValue));
    }

    /** Add a directed edge with no value. */
    public void addEdge(Object source, Object target) {
        addEdge(source, target, null);
    }

    /** Check if an object exists as a node in the graph. */
    public Boolean containsNode(Object obj) {
        return nodeExists(toNode(obj));
    }

    /** Check if a specific edge exists (by source, target, and value). */
    public Boolean containsEdge(Object source, Object target, Object edgeValue) {
        Node a = toNode(source);
        Node b = toNode(target);
        if (!nodeExists(a) || !nodeExists(b)) return false;
        return outgoingEdges.get(a).contains(new Edge(a, b, edgeValue));
    }

    /** Get all edges pointing TO this node (its dependencies). */
    public List<EdgeResult> getIncomingEdges(Object obj) {
        Node node = toNode(obj);
        System.assert(nodeExists(node), 'Node does not exist in graph.');
        return toEdgeResults(incomingEdges.get(node));
    }

    /** Get all edges pointing FROM this node (nodes that depend on it). */
    public List<EdgeResult> getOutgoingEdges(Object obj) {
        Node node = toNode(obj);
        System.assert(nodeExists(node), 'Node does not exist in graph.');
        return toEdgeResults(outgoingEdges.get(node));
    }

    /**
     * Return all nodes in topological order (dependencies before dependents).
     * Throws GraphException if a cycle is detected.
     */
    public List<Object> getSortedNodes() {
        List<Object> result = new List<Object>();
        Set<Node> visited = new Set<Node>();
        Set<Node> expanded = new Set<Node>();

        for (Node node : outgoingEdges.keySet()) {
            exploreNodeRecursive(node, result, visited, expanded);
        }

        // Reverse: DFS produces reverse-topological order
        for (Integer i = 0, sz = result.size(), mid = sz / 2; i < mid; i++) {
            Object tmp = result[i];
            result[i] = result[sz - i - 1]; 
            result[sz - i - 1] = tmp;
        }

        return result;
    }

    // =========================================================================
    // INTERNAL METHODS
    // =========================================================================

    private void addNode(Node node) {
        if (!nodeExists(node)) {
            incomingEdges.put(node, new Set<Edge>());
            outgoingEdges.put(node, new Set<Edge>());
        }
    }
    
    private void addEdge(Edge edge) {
        System.assert(nodeExists(edge.Source), 'Edge source does not exist in graph.');
        System.assert(nodeExists(edge.Target), 'Edge target does not exist in graph.');
        outgoingEdges.get(edge.Source).add(edge);
        incomingEdges.get(edge.Target).add(edge);
    }
    
    private Boolean nodeExists(Node node) {
        return outgoingEdges.containsKey(node);
    }

    private static List<EdgeResult> toEdgeResults(Set<Edge> edges) {
        List<EdgeResult> result = new List<EdgeResult>();
        for (Edge e : edges) {
            result.add(new EdgeResult(e));
        }
        return result;
    }

    /**
     * Depth-first search for topological sorting.
     * Uses visited (currently being explored) and expanded (fully done) sets
     * to detect cycles: if we revisit an open node, there's a cycle.
     */
    private void exploreNodeRecursive(Node node, List<Object> sortedResult, Set<Node> visitedNodes, Set<Node> expandedNodes) {
        if (visitedNodes.contains(node)) {
            if (expandedNodes.contains(node)) return; // already fully explored
            throw new GraphException('Dependency graph contains a cycle.');
        }

        visitedNodes.add(node);

        // Explore all nodes this one points to
        for (Edge e : outgoingEdges.get(node)) {
            exploreNodeRecursive(e.Target, sortedResult, visitedNodes, expandedNodes);
        }

        sortedResult.add(node.Value);
        expandedNodes.add(node);
    }

    /**
     * Convert an object to its Node wrapper. Guarantees the same object instance
     * always maps to the same Node (identity-based, not value-based).
     *
     * For SObjects, uses the SObjectType as the bucket key (since SObject hashCode
     * is unstable - it changes when field values change).
     */
    private Node toNode(Object obj) {
        System.assert(obj != null, 'Node object cannot be null.');

        Object mapKey = obj instanceof sObject ? ((sObject)obj).getSObjectType() : obj;
        List<Node> nodes = identityBucketMap.get(mapKey);

        if (nodes == null) {
            nodes = new List<Node>();
            identityBucketMap.put(mapKey, nodes);
        } else {
            for (Integer i = 0, sz = nodes.size(); i < sz; i++) {
                Node n = nodes[i];
                if (n.Value === obj) return n;
            }
        }

        // Assign a stable hash: SObjects get a sequential hash, others use system hashCode
        Integer idHash = (obj instanceof sObject) ? hashSequence++ * 999961 : System.hashCode(obj); 
        Node result = new Node(obj, idHash);
        nodes.add(result);
        return result;
    }
}