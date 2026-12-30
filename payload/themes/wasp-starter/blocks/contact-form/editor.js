/* The editor side of the contact form block. Visitors never load this file. */
(function (wp) {
  const el = wp.element.createElement;
  const { InspectorControls, useBlockProps } = wp.blockEditor;
  const { PanelBody, TextControl, ToggleControl, Disabled } = wp.components;

  wp.blocks.registerBlockType('wasp/contact-form', {
    edit: function ({ attributes, setAttributes }) {
      const text = (key, label, help) => el(TextControl, {
        label, help, value: attributes[key], onChange: (v) => setAttributes({ [key]: v }),
        __next40pxDefaultSize: true, __nextHasNoMarginBottom: true
      });
      return el('div', useBlockProps(),
        el(InspectorControls, null,
          el(PanelBody, { title: 'Form' },
            el(ToggleControl, { label: 'Ask for a phone number', checked: attributes.showPhone, onChange: (v) => setAttributes({ showPhone: v }), __nextHasNoMarginBottom: true }),
            text('messageLabel', 'Question above the message box'),
            text('buttonText', 'Button'),
            text('thanksText', 'Answer after sending'),
            el('p', null, 'Messages go to the address WASP is set to use, or else to the administration email in Settings, General. It is not set here on purpose: an address in the page could be changed by a visitor.')
          )
        ),
        el(Disabled, null, el(wp.serverSideRender, { block: 'wasp/contact-form', attributes }))
      );
    },
    save: () => null
  });
})(window.wp);
