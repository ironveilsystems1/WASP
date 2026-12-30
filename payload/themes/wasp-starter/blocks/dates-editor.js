/* The editor side of the two date blocks. Visitors never load this file. */
(function (wp) {
  const el = wp.element.createElement;
  const { InspectorControls, useBlockProps } = wp.blockEditor;
  const { PanelBody, TextareaControl, RangeControl, ToggleControl, Disabled } = wp.components;
  const make = (name, panel) => wp.blocks.registerBlockType(name, {
    edit: ({ attributes, setAttributes }) => el('div', useBlockProps(),
      el(InspectorControls, null, el(PanelBody, { title: 'Dates' }, panel(attributes, setAttributes))),
      el(Disabled, null, el(wp.serverSideRender, { block: name, attributes: Object.assign({}, attributes, { className: undefined }) }))),
    save: () => null
  });
  const area = (label, help, value, onChange) => el(TextareaControl, { key: 'a', label, help, value, rows: 9, onChange, __nextHasNoMarginBottom: true });
  make('wasp/next-date', (a, set) => [
    area('One date on each line', 'Month-day | what is due | who it is for. {last} is the year before, {year} the year itself.', a.rows, (rows) => set({ rows })),
    el(RangeControl, { key: 'n', label: 'How many to show', min: 1, max: 8, value: a.count, onChange: (count) => set({ count }), __next40pxDefaultSize: true, __nextHasNoMarginBottom: true }),
    el(ToggleControl, { key: 'w', label: 'Move to the next working day', help: 'As the IRS does: past weekends, federal holidays and Emancipation Day in Washington.', checked: a.workingDay, onChange: (workingDay) => set({ workingDay }), __nextHasNoMarginBottom: true })
  ]);
  make('wasp/open-today', (a, set) => [
    area('One day on each line', 'Day | hours. Leave out the days you are closed.', a.hours, (hours) => set({ hours }))
  ]);
})(window.wp);
