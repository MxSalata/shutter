/// Looks at a question a person typed, before anything is sent to a model, for what may be a patient's number (CONTRACTS 21.10).
/// The person decides: the warning is answered by sending the same question again with sendAsTyped true. In this build only the
/// shape is here, and every question passes.
Class Shutter.Util.QuestionCheck [ Abstract ]
{

/// "" to go on, else the sentence of the warning. It never repeats the number. case is the case the question is about, or "".
ClassMethod Warning(text As %String, case As Shutter.Store.Case = "") As %String
{
    Quit ""
}

}
