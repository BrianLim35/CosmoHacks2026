-- All quantities are illustrative scenario assumptions, not predictions.
local C = {}
C.priorities = { "Academic progress", "Belonging", "Career exploration", "Wellbeing" }
C.rounds = { "Early semester", "Midterms", "Late semester" }
C.cards = {
  {id="study", title="Weekly study blocks", category="Learning", round=1, hours=5, energy=1, priority=1, purpose="Reserve five hours outside class for reading, assignments, and review.", benefit="A regular place for coursework in the calendar", uncertainty="A difficult class may need more than five hours", takeaway="Put two or three study blocks on the calendar."},
  {id="club", title="Coding club", category="Community", round=1, hours=3, energy=1, priority=2, purpose="Try one meeting and allow time to travel or stay for activities.", benefit="A chance to meet peers with a shared interest", uncertainty="Check the actual meeting length and location", takeaway="Attend one meeting before taking on a club role."},
  {id="job", title="Campus work shift", category="Work", round=1, hours=7, energy=2, purpose="Take one paid shift on campus each week.", benefit="Possible income and work experience", uncertainty="Pay, shift length, and availability depend on the employer", takeaway="Confirm pay and shifts before planning other evenings."},
  {id="rest", title="Protected downtime", category="Wellbeing", round=1, hours=3, energy=-2, priority=4, purpose="Keep a three-hour block free for rest or low-pressure time.", benefit="Space to recover and handle a busy week", uncertainty="It can be crowded out unless kept on the calendar", takeaway="Keep one uncommitted block for downtime."},
  {id="elective", title="Extra elective", category="Learning", round=1, hours=6, energy=2, priority=1, purpose="Add an optional course during add/drop; allow six hours for class and work.", benefit="Explore a subject beyond required classes", uncertainty="Actual workload and add/drop rules vary by course", takeaway="Check the syllabus and add/drop deadline first."},
  {id="volunteer", title="Food pantry shift", category="Service", round=1, hours=4, energy=1, priority=2, purpose="Try a weekly local pantry shift including travel.", benefit="Contribute to the community and meet volunteers", uncertainty="Shift availability and travel time vary", takeaway="Check the shift and travel time before committing."},
  {id="group", title="Study group", category="Learning", round=2, hours=2, energy=0, priority=1, requires="study", purpose="Use part of your study plan to review with classmates.", benefit="A chance to explain concepts and ask questions", uncertainty="Group schedules and usefulness vary", takeaway="Invite classmates to one trial study session."},
  {id="mentor", title="Club peer mentor", category="Community", round=2, hours=2, energy=0, priority=2, requires="club", purpose="Ask a more experienced club member for project feedback.", benefit="Specific feedback and a possible connection", uncertainty="A peer may not have time to meet weekly", takeaway="Ask for one feedback meeting, then reassess."},
  {id="portfolio", title="Small project", category="Career", round=2, hours=4, energy=1, priority=3, requires="club", purpose="Build a small example project with a club teammate.", benefit="A concrete way to practise and discuss your skills", uncertainty="Project scope can expand; set a small finish line", takeaway="Define one project milestone you can finish."},
  {id="network", title="Career conversation", category="Career", round=2, hours=2, energy=1, priority=3, purpose="Prepare for and hold one conversation about a field.", benefit="Firsthand information about a possible path", uncertainty="The person may decline or have limited time", takeaway="Send one respectful request for a short chat."},
  {id="internship", title="Summer role search", category="Career", round=3, hours=5, energy=2, priority=3, purpose="Find a few relevant summer roles and draft an application.", benefit="Practise reading criteria and presenting experience", uncertainty="Eligibility, deadlines, and responses vary", takeaway="Check eligibility and draft one tailored application."},
  {id="showcase", title="Pantry project idea", category="Service", round=3, hours=3, energy=1, priority=2, requires="volunteer", purpose="Ask pantry volunteers whether a small improvement would help.", benefit="A chance to contribute beyond a single shift", uncertainty="The pantry may not need a new project", takeaway="Ask what would actually help before proposing work."},
}
C.events = {
  {title="First weeks", text="You have 20 flexible hours in this example week after classes, essentials, and existing obligations.", cap=20},
  {title="Midterm week", text="Two exams need more preparation. Flexible time falls to 15 hours this week. Revise if crowded.", cap=15},
  {title="Busy late week", text="A family obligation takes an evening. Flexible time is 13 hours this week. Adjust without judging the obligation.", cap=13},
}
return C

