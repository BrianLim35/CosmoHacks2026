-- All quantities are illustrative scenario assumptions, not predictions.
local C = {}
C.priorities = { "Academic progress", "Belonging", "Career exploration", "Wellbeing" }
C.rounds = { "Early semester", "Midterms", "Late semester" }
C.cards = {
  {id="study", title="Study rhythm", category="Learning", round=1, hours=5, energy=1, benefit="More predictable study time", uncertainty="May need adjusting around exams", takeaway="Block five study hours each week."},
  {id="club", title="Coding club", category="Community", round=1, hours=3, energy=1, benefit="Meet peers and make things together", uncertainty="Meeting times may shift", takeaway="Attend one club meeting each week."},
  {id="job", title="Campus job", category="Work", round=1, hours=7, energy=2, benefit="Adds $80 weekly in this scenario", uncertainty="Shifts can change", takeaway="Confirm shifts before adding other evenings."},
  {id="rest", title="Protected rest", category="Wellbeing", round=1, hours=3, energy=-2, benefit="Room to recover and adapt", uncertainty="Requires defending the time", takeaway="Keep three hours free for rest."},
  {id="elective", title="Stretch elective", category="Learning", round=1, hours=6, energy=2, benefit="Explore a demanding subject", uncertainty="Workload can spike", takeaway="Check the syllabus before committing."},
  {id="volunteer", title="Community kitchen", category="Service", round=1, hours=4, energy=1, benefit="Contribute locally and meet people", uncertainty="Travel adds friction", takeaway="Try one volunteer shift."},
  {id="group", title="Study group", category="Learning", round=2, hours=2, energy=0, requires="study", benefit="Share exam preparation", uncertainty="Depends on group fit", takeaway="Arrange a weekly group session."},
  {id="mentor", title="Club mentor", category="Community", round=2, hours=2, energy=0, requires="club", benefit="Get feedback on a project", uncertainty="Mentor availability varies", takeaway="Ask a club member for feedback."},
  {id="portfolio", title="Portfolio sprint", category="Career", round=2, hours=4, energy=1, requires="club", benefit="Create a small project sample", uncertainty="Scope could grow", takeaway="Ship one small portfolio piece."},
  {id="network", title="Career coffee chat", category="Career", round=2, hours=2, energy=1, benefit="Learn about one possible path", uncertainty="No guaranteed opportunity", takeaway="Invite one person to a short chat."},
  {id="internship", title="Internship applications", category="Career", round=3, hours=5, energy=2, requires="portfolio", benefit="Explore openings and practise applications", uncertainty="No offer is guaranteed", takeaway="Draft one tailored application."},
  {id="showcase", title="Community showcase", category="Service", round=3, hours=3, energy=1, requires="volunteer", benefit="Share a local project", uncertainty="Event may change", takeaway="Ask organizers about the showcase."},
}
C.events = {
  {title="Orientation settles", text="Your first choices establish a weekly rhythm.", cap=20},
  {title="Exam cluster", text="Two exams land in the same week. Discretionary time falls to 15 hours. Revise if overloaded.", cap=15},
  {title="Family commitment", text="A family responsibility takes another evening. You have 13 discretionary hours this week.", cap=13},
}
return C

