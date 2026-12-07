import type { AdultVariant, PetState } from "./types";

/**
 * Who a juvenile can grow into on each path (docs/design/35, board ㊹). The path still comes from health data and sets
 * the types and stats; the form is only how it looks, picked by the player when it evolves. The first is the default:
 * for an automatic evolution, and for pets that grew up before forms existed. Electric and shadow can't be reached
 * now, but a pet might carry one, so they have a form too.
 */
export const ADULT_FORMS: Record<AdultVariant, readonly string[]> = {
  pure: ["leafcat", "capybara", "squirrel"],
  flying: ["tit", "owl", "moth"],
  fighting: ["bear", "badger", "ringtail"],
  ground: ["rhino", "armadillo", "whirl"],
  dragon: ["tidedragon", "scaledragon", "lavadillo"],
  electric: ["voltfox"],
  shadow: ["shadewolf"],
};

export const isAdultForm = (variant: AdultVariant, form: string) => ADULT_FORMS[variant].includes(form);

/** The adult's form, or null before it is one. */
export function adultForm(pet: Pick<PetState, "stage" | "adultVariant" | "adultForm">): string | null {
  if (pet.stage !== "adult") return null;
  const v = pet.adultVariant ?? "pure";
  return pet.adultForm && isAdultForm(v, pet.adultForm) ? pet.adultForm : ADULT_FORMS[v][0];
}
