namespace Svg
{
    /// <summary>
    /// Parser/model options for SVG 2 static-subset loading.
    /// </summary>
    public sealed class SvgDocumentLoadOptions
    {
        /// <summary>
        /// Initializes a new instance of the <see cref="SvgDocumentLoadOptions"/> class.
        /// </summary>
        public SvgDocumentLoadOptions()
        {
            ProcessingMode = SvgProcessingMode.Static;
            ExternalResources = SvgExternalResourcePolicy.Enabled;
            PreserveUnknownElements = true;
            PreferSvg2Href = true;
        }

        /// <summary>
        /// Gets or sets the SVG processing mode.
        /// </summary>
        public SvgProcessingMode ProcessingMode { get; set; }

        /// <summary>
        /// Gets or sets the external resource policy.
        /// </summary>
        /// <remarks>
        /// The default, <see cref="SvgExternalResourcePolicy.Enabled"/>, lets the resource loader fetch
        /// referenced images, fonts, style sheets and documents, except that a document loaded from a
        /// non-file origin never reads local <c>file:</c> resources. For SVG from untrusted sources
        /// (uploads, server-side rendering) use <see cref="ForUntrustedContent"/>, which allows only
        /// same-document references and <c>data:</c> URLs and so prevents server-side request forgery
        /// and local file disclosure.
        /// </remarks>
        public SvgExternalResourcePolicy ExternalResources { get; set; }

        /// <summary>
        /// Gets or sets a value indicating whether unsupported elements should be preserved in the model.
        /// </summary>
        public bool PreserveUnknownElements { get; set; }

        /// <summary>
        /// Gets or sets a value indicating whether SVG 2 unnamespaced href should win over xlink:href.
        /// </summary>
        public bool PreferSvg2Href { get; set; }

        /// <summary>
        /// Creates options for SVG from untrusted sources: secure static processing, and only
        /// same-document references and <c>data:</c> URLs are resolved.
        /// </summary>
        /// <returns>Hardened load options.</returns>
        public static SvgDocumentLoadOptions ForUntrustedContent()
        {
            return new SvgDocumentLoadOptions
            {
                ProcessingMode = SvgProcessingMode.SecureStatic,
                ExternalResources = SvgExternalResourcePolicy.SameDocumentAndDataOnly
            };
        }

        /// <summary>
        /// Creates a copy of this options object.
        /// </summary>
        /// <returns>A detached copy with the same option values.</returns>
        public SvgDocumentLoadOptions Clone()
        {
            return new SvgDocumentLoadOptions
            {
                ProcessingMode = ProcessingMode,
                ExternalResources = ExternalResources,
                PreserveUnknownElements = PreserveUnknownElements,
                PreferSvg2Href = PreferSvg2Href
            };
        }
    }
}
