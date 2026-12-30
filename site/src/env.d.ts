/// <reference types="astro/client" />
/// <reference path="../.astro/types.d.ts" />
/// <reference types="astro/astro-jsx" />

declare namespace JSX {
	type Element = astroHTML.JSX.Element;
	type IntrinsicElements = astroHTML.JSX.IntrinsicElements;
	type IntrinsicAttributes = astroHTML.JSX.IntrinsicAttributes;
}
