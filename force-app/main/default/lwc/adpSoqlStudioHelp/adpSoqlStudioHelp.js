import { LightningElement } from 'lwc';

/**
 * The help written for SOQL Studio users, in plain words. Each section has a title, some sentences, and
 * optionally a short list. Keeping the text here (not in the page) makes it easy to update in one place.
 */
const SECTIONS = [
    {
        title: 'What SOQL Studio is for',
        paragraphs: [
            'A dataset is a saved question such as "all Accounts in the Technology industry". Jobs use a dataset to know which records to work on.',
            'SOQL Studio lets you build that question by picking from lists. You never type a query yourself, so there are no typing mistakes and nothing unsafe can sneak in.'
        ]
    },
    {
        title: 'Quick start: build a dataset in five steps',
        points: [
            'Details tab: give the dataset a clear name and a short description.',
            'Query tab: choose the object (for example Account), then pick the fields you want to see on the Fields tab.',
            'Filters tab: add conditions to narrow the records down. Skip this to include every record of the object.',
            'Press Check. The Preview tab shows the finished query and a few example records. Press Count records there if you also want to know how many records it matches.',
            'Press Save dataset. Every check runs again on save. Tick Active on the Details tab if the dataset should be ready for jobs right away.'
        ]
    },
    {
        title: 'Fields (what to show)',
        paragraphs: [
            'Pick a field and press Add field. To use a field of a related record, choose the "go into parent" entry, then pick the field there. For example, Owner then Name. You can go up to five parents deep.',
            'Some fields offer "Show as" choices. For example, a picklist can be shown as its label instead of its stored value. Leave it as it is unless you need the other form.'
        ]
    },
    {
        title: 'Filters (which records to include)',
        paragraphs: [
            'Each filter has a field, a condition and a value. The condition list only shows what makes sense for the field you picked, so you cannot choose something Salesforce would refuse.',
            'Filters live in groups. A group is either "All of these (AND)" or "Any of these (OR)". The Not button flips the meaning of the whole group. Add a group inside a group when you need more complex logic.'
        ],
        points: [
            'Is empty (null) means the field was never filled in. Is blank means the field holds empty text. They are different, so pick the one you mean. Blank only exists for text fields.',
            'Values are fixed. You pick a date from a calendar, a picklist value from the list, or a date word such as Today or Last N days. Dates written as words stay up to date by themselves.',
            'Typing is only needed for text and number fields. What you type is checked against the field before you can save.',
            '"Is in the result of another query" lets you match records found by a smaller query on another object.'
        ]
    },
    {
        title: 'Sort (the order of the results)',
        paragraphs: [
            'Add one or more sort rules. The first rule sorts first; use the arrows to change the order. For each rule choose the direction and where empty values go.'
        ]
    },
    {
        title: 'Child lists (related records under each record)',
        paragraphs: [
            'A child list shows related records under every main record, such as the Contacts of each Account. Add one, then choose its fields, filters and sort just like the main query.',
            'You can add up to 20 child lists. A child list cannot have child lists of its own.'
        ]
    },
    {
        title: 'Check and Preview',
        paragraphs: [
            'Check never saves anything. It tests the query on your org and shows the finished query and a few example records. If it finds none, you still can save, but double check your filters.',
            'Counting has its own button, Count records, because counting a very large object can take a while. Saving and checking never wait for it. On a dataset page, Count records also remembers the number (only while the dataset is switched off).',
            'The count is a snapshot of right now. Records change, so the number can be different when a job runs.'
        ]
    },
    {
        title: 'Switching a dataset on and off',
        paragraphs: [
            'A dataset has to be switched on (Active) before jobs can use it. It can only be switched on right after its query passes all checks. Every save and every switch on runs the checks again.',
            'A dataset that is switched on is locked: nobody can change its name, description or query. To edit it, switch it off first, make your changes, and switch it back on. A switched-on dataset also cannot be deleted.'
        ]
    },
    {
        title: 'Who can do what',
        points: [
            'ADP SOQL Designer: builds, edits, switches on and off, and imports datasets.',
            'ADP Admin: can see datasets and logs, and is the only role that can delete a dataset (only when it is switched off).',
            'ADP User: can see datasets and logs.',
            'Everyone with access can export datasets to a file.'
        ]
    },
    {
        title: 'Moving datasets to another org (import and export)',
        paragraphs: [
            'Use the Dataset Transfer tab of the Async Data Pro app. Export saves the datasets you choose into a file. Import reads such a file in the other org.',
            'Imported datasets are checked in the new org exactly like a normal save, and they always arrive switched off. If an object or field does not exist there, that dataset is refused with a message that says why.'
        ]
    },
    {
        title: 'What SOQL Studio does not do',
        points: [
            'Only SELECT, FROM, WHERE and ORDER BY are supported. There is no LIMIT, OFFSET, GROUP BY, HAVING or counting and summing.',
            'There is no way to use a variable in a filter. A dataset always means the same thing until someone edits it here.',
            'Some objects and fields are hidden because Salesforce does not allow them in this kind of query.'
        ]
    },
    {
        title: 'If something goes wrong',
        paragraphs: [
            'Messages say what went wrong and what to do next. A warning icon on a tab means that tab still needs your attention.',
            'If you see "Something went wrong in SOQL Studio", try again. If it keeps happening, ask an admin to look at the ADP Logs tab, where the details are saved.'
        ]
    }
];

/** The Help tab of SOQL Studio: short explanations in plain language, in collapsible sections. */
export default class AdpSoqlStudioHelp extends LightningElement {
    /** The first section starts open so the page never looks empty. */
    activeSections = [SECTIONS[0].title];

    get sections() {
        return SECTIONS.map((section, sectionIndex) => ({
            key: 'section-' + sectionIndex,
            title: section.title,
            paragraphs: (section.paragraphs || []).map((text, index) => ({ key: 'p-' + sectionIndex + '-' + index, text })),
            points: (section.points || []).map((text, index) => ({ key: 'b-' + sectionIndex + '-' + index, text })),
            hasPoints: Boolean(section.points && section.points.length)
        }));
    }
}