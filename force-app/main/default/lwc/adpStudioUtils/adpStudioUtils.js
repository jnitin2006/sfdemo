/**
 * Shared helpers for the SOQL Studio screens.
 *
 * Why it exists: several components need the same limits, the same "empty" shapes for new filters and
 * child lists, and the same way of turning an error into words. Keeping them here means each rule lives in
 * exactly one place. This file only holds plain data and small functions; it shows nothing on screen.
 */

/** Limits that mirror the rules in ADP_SoqlConstants (Salesforce enforces them again when saving). */
export const LIMITS = Object.freeze({
    MAX_PARENT_LEVELS: 5,
    MAX_CHILD_QUERIES: 20,
    MAX_FILTER_NESTING: 10
});

/** Exact words the Apex recipe expects. Keep in step with ADP_SoqlCriteria. */
export const RECIPE = Object.freeze({
    ALL_OF: 'ALL_OF',
    ANY_OF: 'ANY_OF',
    NONE: 'NONE',
    EQUALS: 'EQUALS',
    ASCENDING: 'ASCENDING',
    DEFAULT_ORDER: 'DEFAULT_ORDER',
    TEXT_VALUE: 'TEXT_VALUE',
    NUMBER_VALUE: 'NUMBER_VALUE',
    BOOLEAN_VALUE: 'BOOLEAN_VALUE',
    DATE_VALUE: 'DATE_VALUE',
    DATETIME_VALUE: 'DATETIME_VALUE',
    DATE_LITERAL: 'DATE_LITERAL'
});

/** Comparisons that need no typed value (the field is only checked for being empty or filled). */
export const NO_VALUE_COMPARISONS = Object.freeze(['IS_NULL', 'IS_NOT_NULL', 'IS_BLANK', 'IS_NOT_BLANK']);

/** Comparisons that take a list of values instead of one. */
export const LIST_COMPARISONS = Object.freeze(['IN_LIST', 'NOT_IN_LIST', 'INCLUDES_ANY', 'EXCLUDES_ANY']);

/** Comparisons that match records found by another query. */
export const SUBQUERY_COMPARISONS = Object.freeze(['IN_SUBQUERY', 'NOT_IN_SUBQUERY']);

/** Counter behind newKey(); only ever goes up so keys never repeat. */
let counter = 0;

/**
 * Makes a small unique key. The screen needs keys to draw lists; they are removed before saving.
 * @returns {string} A key such as "k7".
 */
export function newKey() {
    counter += 1;
    return 'k' + counter;
}

/** @returns {object} A fresh, empty group of filters (joined with AND). */
export function emptyFilterGroup() {
    return {
        key: newKey(),
        combineWith: RECIPE.ALL_OF,
        isNegated: false,
        conditions: [],
        groups: []
    };
}

/** @returns {object} A fresh filter row that still needs a field and a comparison. */
export function emptyCondition() {
    return {
        key: newKey(),
        fieldPath: '',
        fieldFunction: RECIPE.NONE,
        comparison: '',
        values: []
    };
}

/** @returns {object} A fresh, empty selection (fields to show). */
export function emptySelection() {
    return { fields: [] };
}

/**
 * @param {string} relationshipName The child list, for example Contacts.
 * @returns {object} A fresh child list with nothing chosen yet.
 */
export function emptyChildQuery(relationshipName) {
    return {
        key: newKey(),
        relationshipName,
        selection: emptySelection(),
        filter: emptyFilterGroup(),
        orderBy: []
    };
}

/** @returns {object} A fresh, empty recipe. */
export function emptyRecipe() {
    return {
        baseObject: '',
        selection: emptySelection(),
        childQueries: [],
        filter: emptyFilterGroup(),
        orderBy: []
    };
}

/**
 * Adds the screen-only keys to a recipe loaded from a saved dataset, so lists can be drawn.
 * @param {object} saved The recipe as saved (no keys).
 * @returns {object} A copy of the recipe with keys added everywhere they are needed.
 */
export function withKeys(saved) {
    const recipe = JSON.parse(JSON.stringify(saved || emptyRecipe()));
    const keyGroup = (filterGroup) => {
        const group = filterGroup || emptyFilterGroup();
        group.key = newKey();
        group.conditions = (group.conditions || []).map((condition) => ({ ...condition, key: newKey() }));
        group.groups = (group.groups || []).map(keyGroup);
        return group;
    };
    recipe.selection = recipe.selection || emptySelection();
    recipe.filter = keyGroup(recipe.filter);
    recipe.orderBy = (recipe.orderBy || []).map((item) => ({ ...item, key: newKey() }));
    recipe.childQueries = (recipe.childQueries || []).map((child) => ({
        ...child,
        key: newKey(),
        selection: child.selection || emptySelection(),
        filter: keyGroup(child.filter),
        orderBy: (child.orderBy || []).map((item) => ({ ...item, key: newKey() }))
    }));
    return recipe;
}

/**
 * Turns the screen's recipe into the JSON text Apex expects. Screen-only keys are left out, and so are
 * empty texts: an empty text would be read as an invalid choice, whereas a missing one lets Apex say
 * clearly what still needs to be filled in.
 * @param {object} recipe The recipe being edited.
 * @returns {string} JSON text.
 */
export function toCriteriaJson(recipe) {
    return JSON.stringify(recipe, (name, value) => (name === 'key' || value === '' ? undefined : value));
}

/**
 * Counts the filter rows in a group and in every group inside it.
 * @param {object} group The filter group (may be empty).
 * @returns {number} How many conditions there are.
 */
export function countConditions(group) {
    if (!group) {
        return 0;
    }
    const own = group.conditions ? group.conditions.length : 0;
    return (group.groups || []).reduce((total, inner) => total + countConditions(inner), own);
}

/**
 * Turns whatever went wrong into one readable sentence.
 * @param {*} error The error from a call to Apex or from the screen.
 * @returns {string} A message a person can act on.
 */
export function readableError(error) {
    if (!error) {
        return 'Something went wrong. Try again.';
    }
    if (error.body && typeof error.body.message === 'string') {
        return error.body.message;
    }
    if (Array.isArray(error.body) && error.body.length && error.body[0].message) {
        return error.body[0].message;
    }
    return error.message || 'Something went wrong. Try again.';
}

/**
 * Turns a list of {value, label} choices into the shape lightning-combobox needs (the same shape).
 * Returns an empty list for anything that is not a list, so templates never break.
 * @param {Array} choices The choices.
 * @returns {Array} Options.
 */
export function asOptions(choices) {
    return Array.isArray(choices) ? choices.map((choice) => ({ label: choice.label, value: choice.value })) : [];
}

/**
 * Tells a parent that something changed, with the new value as the detail.
 * @param {HTMLElement} component The component sending the message.
 * @param {string} eventName The message name.
 * @param {*} detail What changed.
 */
export function announce(component, eventName, detail) {
    component.dispatchEvent(new CustomEvent(eventName, { detail }));
}

/**
 * Makes a copy of a list with one item swapped with its neighbour (for the up and down arrows).
 * @param {Array} list The list.
 * @param {number} index The item to move.
 * @param {number} step -1 to move it earlier, 1 to move it later.
 * @returns {Array|undefined} The reordered copy, or nothing when the item cannot move that way.
 */
export function moveItem(list, index, step) {
    const target = index + step;
    if (target < 0 || target >= list.length) {
        return undefined;
    }
    const reordered = [...list];
    [reordered[index], reordered[target]] = [reordered[target], reordered[index]];
    return reordered;
}

/**
 * Makes a copy of a list without one item.
 * @param {Array} list The list.
 * @param {number} index The item to leave out.
 * @returns {Array} The shorter copy.
 */
export function removeAt(list, index) {
    return list.filter((item, position) => position !== index);
}

/**
 * Makes a copy of a list where one item is changed.
 * @param {Array} list The list.
 * @param {number} index The item to change.
 * @param {object} patch The values to change on it.
 * @returns {Array} The changed copy.
 */
export function replaceAt(list, index, patch) {
    return list.map((item, position) => (position === index ? { ...item, ...patch } : item));
}
/** The words that start a new line when a query is shown for reading (only at the top level, never inside a child list). */
const SOQL_LINE_STARTS = [' FROM ', ' WHERE ', ' ORDER BY '];

/**
 * Splits a finished query into readable lines: SELECT, FROM, WHERE and ORDER BY each start a line.
 * Child lists (in brackets) stay on the SELECT line, because a split inside brackets would be misleading.
 * This is for showing only; the saved query is never changed.
 * @param {string} soql The query text.
 * @returns {Array<{number: number, text: string, key: string}>} The lines, numbered from 1.
 */
export function formatSoql(soql) {
    if (!soql) {
        return [];
    }
    const lines = [];
    let depth = 0;
    let start = 0;
    for (let index = 0; index < soql.length; index++) {
        const char = soql[index];
        if (char === '(') {
            depth++;
        } else if (char === ')') {
            depth--;
        } else if (depth === 0) {
            const hit = SOQL_LINE_STARTS.find((word) => soql.startsWith(word, index));
            if (hit) {
                lines.push(soql.substring(start, index));
                start = index + 1;
            }
        }
    }
    lines.push(soql.substring(start));
    return lines.map((text, position) => ({ number: position + 1, text, key: 'line' + position }));
}