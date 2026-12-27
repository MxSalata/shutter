/// The site profile's settings behind the groups (CONTRACTS 21.2): app_ack and refusal_causes on a receiver, notices on the
/// profile. All are off when absent. It holds what a save refuses and one reader for each, every default filled in; the census's
/// two settings are with the census (Shutter.Util.FailureCensus). Pure but for the readers' default profile.
Class Shutter.Util.GroupSettings [ Abstract ]
{

/// The causes a rule may name. Fixed, since what is said and read beside each is fixed.
Parameter CAUSES = "unknown_code,patient_not_found,demographics_mismatch,merge_failed,duplicate,character,other";

/// What a notice may be about.
Parameter EVENTS = "approval_waiting,approval_expiring,no_case,no_answer,cause,cant_judge";

/// The most rules a receiver may have.
Parameter MAXRULES = 50;

/// What is wrong with app_ack or refusal_causes on one receiver's entry, with the field named, or "".
ClassMethod ReceiverProblem(r As %DynamicObject, at As %String) As %String
{
    Set problem = ..AppAckProblem(r, at _ ".app_ack")
    Quit:problem'="" problem
    Quit ..CausesProblem(r, at _ ".refusal_causes")
}

ClassMethod AppAckProblem(r As %DynamicObject, at As %String) As %String [ Private ]
{
    Quit:'r.%IsDefined("app_ack") ""
    If r.%GetTypeOf("app_ack") '= "object" Quit at _ ": must be an object"
    Set a = r.%Get("app_ack")
    Set iter = a.%GetIterator()
    While iter.%GetNext(.k, .v) { If '$LISTFIND($LISTBUILD("mode", "feed", "types", "limit_minutes"), k) Return at _ "." _ k _ ": unknown setting" }
    If a.%IsDefined("mode") && '$LISTFIND($LISTBUILD("off", "measure", "on"), a.%Get("mode")) Quit at _ ".mode: must be off, measure or on"
    If a.%IsDefined("feed") && ((a.%GetTypeOf("feed") '= "string") || (a.%Get("feed") = "")) Quit at _ ".feed: must be the item that receives the answers"
    If a.%IsDefined("types") {
        If a.%GetTypeOf("types") '= "array" Quit at _ ".types: must be an array of message types, such as ORM^O01"
        Set types = a.%Get("types")
        Set iter = types.%GetIterator()
        While iter.%GetNext(.i, .t) { If (types.%GetTypeOf(i) '= "string") || '$MATCH(t, "[A-Z][A-Z0-9]{2}\^[A-Z][A-Z0-9]{2}") Return at _ ".types[" _ i _ "]: must be a message type and event, such as ORM^O01" }
    }
    If a.%IsDefined("limit_minutes") {
        Set n = a.%Get("limit_minutes")
        If (a.%GetTypeOf("limit_minutes") '= "number") || (n '= (n \ 1)) || (n < 5) || (n > 10080) Quit at _ ".limit_minutes: must be a whole number from 5 to 10080"
    }
    // The connection itself carries the application's answer there, so there is no second one to wait for.
    If r.%Get("ack_level") = "application" Quit at _ ": is not for a receiver whose ack_level is application"
    If r.%GetTypeOf("watch") '= "object" Quit at _ ": needs watch, which names the item the messages go to"
    Set mode = $SELECT(a.%IsDefined("mode"): a.%Get("mode"), 1: "off")
    If (mode '= "off") && 'a.%IsDefined("feed") Quit at _ ".feed: needed when mode is " _ mode
    If (mode = "on") && ('a.%IsDefined("types") || (a.types.%Size() = 0)) Quit at _ ".types: needed when mode is on"
    If (mode = "on") && 'a.%IsDefined("limit_minutes") Quit at _ ".limit_minutes: needed when mode is on: take it from what measure showed"
    Quit ""
}

ClassMethod CausesProblem(r As %DynamicObject, at As %String) As %String [ Private ]
{
    Quit:'r.%IsDefined("refusal_causes") ""
    If r.%GetTypeOf("refusal_causes") '= "object" Quit at _ ": must be an object"
    Set c = r.%Get("refusal_causes")
    Set iter = c.%GetIterator()
    While iter.%GetNext(.k, .v) { If '$LISTFIND($LISTBUILD("enabled", "adt_items", "rules"), k) Return at _ "." _ k _ ": unknown setting" }
    If c.%IsDefined("enabled") && (c.%GetTypeOf("enabled") '= "boolean") Quit at _ ".enabled: must be true or false"
    If c.%IsDefined("adt_items") {
        If c.%GetTypeOf("adt_items") '= "array" Quit at _ ".adt_items: must be an array of item names"
        Set items = c.%Get("adt_items")
        If items.%Size() > 20 Quit at _ ".adt_items: must be 20 items or fewer"
        Set iter = items.%GetIterator()
        While iter.%GetNext(.i, .v) { If (items.%GetTypeOf(i) '= "string") || (v = "") Return at _ ".adt_items[" _ i _ "]: must be an item's name" }
    }
    Quit:'c.%IsDefined("rules") ""
    If c.%GetTypeOf("rules") '= "array" Quit at _ ".rules: must be an array"
    Set rules = c.%Get("rules")
    If rules.%Size() > ..#MAXRULES Quit at _ ".rules: must be " _ ..#MAXRULES _ " rules or fewer"
    Set iter = rules.%GetIterator()
    While iter.%GetNext(.i, .rule) {
        Set here = at _ ".rules[" _ i _ "]"
        If rules.%GetTypeOf(i) '= "object" Return here _ ": must be an object"
        Set ki = rule.%GetIterator()
        While ki.%GetNext(.k, .v) {
            If '$LISTFIND($LISTBUILD("id", "cause", "label", "code", "phrase", "call"), k) Return here _ "." _ k _ ": unknown setting"
            If rule.%GetTypeOf(k) '= "string" Return here _ "." _ k _ ": must be a string"
        }
        Set id = rule.%Get("id")
        If '$MATCH(id, "[A-Za-z0-9-]{1,64}") Return here _ ".id: must be 1 to 64 letters, digits and hyphens"
        If $DATA(have(id)) Return here _ ".id: must be unique"
        Set have(id) = ""
        If '$LISTFIND($LISTFROMSTRING(..#CAUSES), rule.%Get("cause")) Return here _ ".cause: must be one of " _ $REPLACE(..#CAUSES, ",", ", ")
        If $LENGTH(rule.%Get("label")) > 80 Return here _ ".label: must be 80 characters or fewer"
        If $LENGTH(rule.%Get("call")) > 400 Return here _ ".call: must be 400 characters or fewer"
        If $LENGTH(rule.%Get("code")) > 40 Return here _ ".code: must be 40 characters or fewer"
        Set phrase = $ZSTRIP(rule.%Get("phrase"), "<>W")
        If (rule.%Get("code") = "") && (phrase = "") Return here _ ": needs a code, a phrase or both"
        // A short phrase would fit refusals that have nothing to do with it.
        If (phrase '= "") && (($LENGTH(phrase) < 6) || ($LENGTH(phrase) > 200)) Return here _ ".phrase: must be 6 to 200 characters"
    }
    Quit ""
}

/// What is wrong with a profile's notices block, or "".
ClassMethod NoticesProblem(p As %DynamicObject) As %String
{
    Quit:'p.%IsDefined("notices") ""
    If p.%GetTypeOf("notices") '= "object" Quit "notices: must be an object"
    Set n = p.%Get("notices")
    Set iter = n.%GetIterator()
    While iter.%GetNext(.k, .v) { If '$LISTFIND($LISTBUILD("enabled", "events", "approval_expiring_hours"), k) Return "notices." _ k _ ": unknown setting" }
    If n.%IsDefined("enabled") && (n.%GetTypeOf("enabled") '= "boolean") Quit "notices.enabled: must be true or false"
    If n.%IsDefined("events") {
        If n.%GetTypeOf("events") '= "array" Quit "notices.events: must be an array"
        Set events = n.%Get("events")
        Set iter = events.%GetIterator()
        While iter.%GetNext(.i, .v) { If (events.%GetTypeOf(i) '= "string") || '$LISTFIND($LISTFROMSTRING(..#EVENTS), v) Return "notices.events[" _ i _ "]: must be one of " _ $REPLACE(..#EVENTS, ",", ", ") }
    }
    If n.%IsDefined("approval_expiring_hours") {
        Set h = n.%Get("approval_expiring_hours")
        If (n.%GetTypeOf("approval_expiring_hours") '= "number") || (h '= (h \ 1)) || (h < 1) || (h > 168) Quit "notices.approval_expiring_hours: must be a whole number from 1 to 168"
    }
    Quit ""
}

/// A receiver's app_ack with every setting present: {"mode", "feed", "types", "limitMinutes"}; mode off when the entry has none.
ClassMethod AppAck(entry As %DynamicObject) As %DynamicObject
{
    Set out = {"mode": "off", "feed": "", "types": [], "limitMinutes": 0}
    Quit:'$ISOBJECT(entry) out
    Quit:entry.%GetTypeOf("app_ack")'="object" out
    Set a = entry.%Get("app_ack")
    If a.%IsDefined("mode") Set out.mode = a.%Get("mode")
    Set out.feed = a.%Get("feed")
    If a.%GetTypeOf("types") = "array" Set out.types = a.%Get("types")
    Do out.%Set("limitMinutes", +a.%Get("limit_minutes"), "number")
    Quit out
}

/// A receiver's refusal_causes with every setting present: {"enabled", "adtItems", "rules"}.
ClassMethod Causes(entry As %DynamicObject) As %DynamicObject
{
    Set out = {"adtItems": [], "rules": []}
    Do out.%Set("enabled", 0, "boolean")
    Quit:'$ISOBJECT(entry) out
    Quit:entry.%GetTypeOf("refusal_causes")'="object" out
    Set c = entry.%Get("refusal_causes")
    Do out.%Set("enabled", (c.%GetTypeOf("enabled") = "boolean") && c.%Get("enabled"), "boolean")
    If c.%GetTypeOf("adt_items") = "array" Set out.adtItems = c.%Get("adt_items")
    If c.%GetTypeOf("rules") = "array" Set out.rules = c.%Get("rules")
    Quit out
}

/// The profile's notices with every setting present: {"enabled", "events", "expiringHours"}. With no events named, all of them.
ClassMethod Notices(profile As %DynamicObject = "") As %DynamicObject
{
    If '$ISOBJECT(profile) Set profile = ##class(Shutter.Store.SiteProfile).Current()
    Set out = {"events": [], "expiringHours": 4}
    Do out.%Set("enabled", 0, "boolean")
    Set n = $SELECT(profile.%GetTypeOf("notices") = "object": profile.%Get("notices"), 1: {})
    Do out.%Set("enabled", (n.%GetTypeOf("enabled") = "boolean") && n.%Get("enabled"), "boolean")
    If n.%GetTypeOf("events") = "array" {
        Set out.events = n.%Get("events")
    } Else {
        For i = 1:1:$LENGTH(..#EVENTS, ",") { Do out.events.%Push($PIECE(..#EVENTS, ",", i)) }
    }
    If n.%GetTypeOf("approval_expiring_hours") = "number" Do out.%Set("expiringHours", n.%Get("approval_expiring_hours"), "number")
    Quit out
}

/// The receivers' entries whose part is on: part is answers (app_ack measure or on) or causes (refusal_causes.enabled).
ClassMethod ReceiversWith(part As %String, profile As %DynamicObject = "") As %DynamicArray
{
    If '$ISOBJECT(profile) Set profile = ##class(Shutter.Store.SiteProfile).Current()
    Set out = []
    Quit:'$ISOBJECT(profile.%Get("receivers")) out
    Set iter = profile.receivers.%GetIterator()
    While iter.%GetNext(.i, .entry) {
        Set on = $CASE(part, "answers": ..AppAck(entry).mode '= "off", "causes": ..Causes(entry).enabled, : 0)
        If on Do out.%Push(entry)
    }
    Quit out
}

}
