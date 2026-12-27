/// What a save of the site profile accepts and refuses for the settings behind the groups (CONTRACTS 21.2), and what the readers
/// give for a profile that has none. No instance state is read or written.
Class Shutter.Test.GroupSettings Extends %UnitTest.TestCase
{

/// Each row: part (the receiver's key, notices or failure_census), the value, and a word of the refusal ("" is accepted).
XData Rows [ MimeType = application/json ]
{
[
 ["app_ack", {"mode": "off"}, ""],
 ["app_ack", {"mode": "measure", "feed": "Lab Answers"}, ""],
 ["app_ack", {"mode": "on", "feed": "Lab Answers", "types": ["ORM^O01"], "limit_minutes": 240}, ""],
 ["app_ack", "on", "must be an object"],
 ["app_ack", {"mode": "sometimes"}, ".mode"],
 ["app_ack", {"limit": 5}, ".limit: unknown setting"],
 ["app_ack", {"mode": "measure"}, ".feed: needed"],
 ["app_ack", {"mode": "on", "feed": "Lab Answers", "limit_minutes": 240}, ".types: needed"],
 ["app_ack", {"mode": "on", "feed": "Lab Answers", "types": [], "limit_minutes": 240}, ".types: needed"],
 ["app_ack", {"mode": "on", "feed": "Lab Answers", "types": ["ORM^O01"]}, ".limit_minutes: needed"],
 ["app_ack", {"mode": "off", "limit_minutes": 4}, ".limit_minutes: must be"],
 ["app_ack", {"mode": "off", "limit_minutes": 10081}, ".limit_minutes: must be"],
 ["app_ack", {"mode": "off", "limit_minutes": 7.5}, ".limit_minutes: must be"],
 ["app_ack", {"mode": "off", "limit_minutes": "240"}, ".limit_minutes: must be"],
 ["app_ack", {"mode": "off", "types": ["ORM^O01^ORM_O01"]}, ".types[0]"],
 ["app_ack", {"mode": "off", "types": ["orders"]}, ".types[0]"],
 ["refusal_causes", {"enabled": true}, ""],
 ["refusal_causes", {"enabled": true, "adt_items": ["ADT to Lab"], "rules": [{"id": "lab-code", "cause": "unknown_code", "label": "Not in the table", "code": "103", "call": "Lab systems"}, {"id": "no-patient", "cause": "patient_not_found", "phrase": "Patient not found"}]}, ""],
 ["refusal_causes", {"enabled": "yes"}, ".enabled"],
 ["refusal_causes", {"on": true}, ".on: unknown setting"],
 ["refusal_causes", {"adt_items": [""]}, ".adt_items[0]"],
 ["refusal_causes", {"rules": [{"id": "a b", "cause": "other", "code": "1"}]}, ".id"],
 ["refusal_causes", {"rules": [{"cause": "other", "code": "1"}]}, ".id"],
 ["refusal_causes", {"rules": [{"id": "a", "cause": "other", "code": "1"}, {"id": "a", "cause": "other", "code": "2"}]}, "rules[1].id: must be unique"],
 ["refusal_causes", {"rules": [{"id": "a", "cause": "bad_luck", "code": "1"}]}, ".cause"],
 ["refusal_causes", {"rules": [{"id": "a", "cause": "other"}]}, "needs a code, a phrase or both"],
 ["refusal_causes", {"rules": [{"id": "a", "cause": "other", "phrase": "error"}]}, ".phrase"],
 ["refusal_causes", {"rules": [{"id": "a", "cause": "other", "code": 103}]}, ".code: must be a string"],
 ["refusal_causes", {"rules": [{"id": "a", "cause": "other", "code": "1", "pattern": ".*"}]}, ".pattern: unknown setting"],
 ["notices", {"enabled": true}, ""],
 ["notices", {"enabled": true, "events": ["no_case"], "approval_expiring_hours": 4}, ""],
 ["notices", {"enabled": 1}, "notices.enabled"],
 ["notices", {"events": ["everything"]}, "notices.events[0]"],
 ["notices", {"approval_expiring_hours": 0}, "notices.approval_expiring_hours"],
 ["notices", {"to": "me"}, "notices.to: unknown setting"],
 ["failure_census", {"enabled": true, "schedule_hours": 24}, ""],
 ["failure_census", {"schedule_hours": 0, "routers": true}, ""],
 ["failure_census", {"schedule_hours": 25}, "schedule_hours"],
 ["failure_census", {"schedule_hours": 12, "max_window_hours": 6}, "no more than max_window_hours"],
 ["failure_census", {"routers": "all"}, "failure_census.routers"]
]
}

Method TestRows()
{
    Set rows = [].%FromJSON(##class(%Dictionary.CompiledXData).%OpenId($CLASSNAME() _ "||Rows").Data)
    Set iter = rows.%GetIterator()
    While iter.%GetNext(.i, .row) {
        Set part = row.%Get(0), want = row.%Get(2)
        If part = "notices" {
            Set p = {} Do p.%Set(part, row.%Get(1))
            Set problem = ##class(Shutter.Util.GroupSettings).NoticesProblem(p)
        } ElseIf part = "failure_census" {
            Set p = {} Do p.%Set(part, row.%Get(1))
            Set problem = ##class(Shutter.Util.FailureCensus).ProfileProblem(p)
        } Else {
            Set r = {"name": "Lab", "watch": {"namespace": "SITE", "item": "Lab Out"}}
            Do r.%Set(part, row.%Get(1))
            Set problem = ##class(Shutter.Util.GroupSettings).ReceiverProblem(r, "receivers[0]")
        }
        If want = "" { Do $$$AssertEquals(problem, "", i _ " accepted: " _ row.%ToJSON()) } Else { Do $$$AssertTrue(problem [ want, i _ " refused by " _ want _ ": " _ problem) }
    }
}

/// app_ack needs the watch, and is not for a receiver whose connection already carries the application's answer.
Method TestAppAckBeside()
{
    Set g = "Shutter.Util.GroupSettings", on = {"mode": "measure", "feed": "Lab Answers"}
    Do $$$AssertTrue($CLASSMETHOD(g, "ReceiverProblem", {"name": "Lab", "app_ack": (on)}, "r") [ "needs watch", "no watch")
    Do $$$AssertTrue($CLASSMETHOD(g, "ReceiverProblem", {"name": "Lab", "ack_level": "application", "watch": {"namespace": "S", "item": "L"}, "app_ack": (on)}, "r") [ "ack_level is application", "an answer on the connection")
}

/// The profile's own save takes the new keys and still refuses an unknown one.
Method TestWholeProfile()
{
    Set p = {}.%FromJSON(##class(Shutter.Store.SiteProfile).Current().%ToJSON()), s = "Shutter.Store.SiteProfile"
    Do $$$AssertEquals($CLASSMETHOD(s, "Validate", p), "", "the profile in force is valid")
    Set p.notices = {"enabled": true}
    Do $$$AssertEquals($CLASSMETHOD(s, "Validate", p), "", "with notices")
    Do p.receivers.%Get(0).%Set("refusal_causes", {"enabled": true, "rules": [{"id": "x", "cause": "nonsense", "code": "1"}]})
    Do $$$AssertTrue($CLASSMETHOD(s, "Validate", p) [ "receivers[0].refusal_causes.rules[0].cause", "a receiver's rule is checked: " _ $CLASSMETHOD(s, "Validate", p))
    Do p.receivers.%Get(0).%Remove("refusal_causes")
    Set p.noticess = {}
    Do $$$AssertTrue($CLASSMETHOD(s, "Validate", p) [ "unknown field", "an unknown key is refused")
}

/// Every default is off, and a reader never gives back less than its full shape.
Method TestDefaults()
{
    Set g = "Shutter.Util.GroupSettings"
    Do $$$AssertEquals($CLASSMETHOD(g, "AppAck", {"name": "Lab"}).%ToJSON(), "{""mode"":""off"",""feed"":"""",""types"":[],""limitMinutes"":0}", "app_ack")
    Do $$$AssertEquals($CLASSMETHOD(g, "Causes", "").%ToJSON(), "{""adtItems"":[],""rules"":[],""enabled"":false}", "refusal_causes")
    Set n = $CLASSMETHOD(g, "Notices", {"receivers": []})
    Do $$$AssertEquals(n.enabled _ "|" _ n.events.%Size() _ "|" _ n.expiringHours, "0|6|4", "notices")
    Do $$$AssertEquals($CLASSMETHOD(g, "ReceiversWith", "answers", {"receivers": [{"name": "A"}, {"name": "B", "app_ack": {"mode": "on"}}]}).%Get(0).name, "B", "only the receiver that has it on")
    Set c = ##class(Shutter.Util.FailureCensus).Settings({"receivers": []})
    Do $$$AssertEquals(c."schedule_hours" _ "|" _ c.routers, "0|0", "the census by itself")
}

}
